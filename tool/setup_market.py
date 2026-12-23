"""Provision the produce market using the local Appwrite admin configuration."""
import json
import time
from urllib.request import Request, urlopen
from urllib.error import HTTPError

config = json.load(open('config/dart_defines.json'))
endpoint = config['APPWRITE_ENDPOINT']
assert endpoint == 'https://sgp.cloud.appwrite.io/v1'
headers = {'Content-Type': 'application/json',
           'X-Appwrite-Project': config['APPWRITE_PROJECT_ID'],
           'X-Appwrite-Key': config['APPWRITE_API_KEY']}


def call(path, body=None, method=None):
    request = Request(endpoint + path, None if body is None else json.dumps(body).encode(), headers, method=method)
    try:
        with urlopen(request, timeout=25) as response:
            return json.load(response)
    except HTTPError as error:
        if error.code == 404 and body is None:
            return None
        raise SystemExit(error.read().decode()[:350])


db = '/tablesdb/' + config['APPWRITE_DATABASE_ID']
table = db + '/tables/produce_listings'
bucket = '/storage/buckets/agricultural-documents'
permissions = ['create("users")', 'read("users")']
if not call(table):
    call(db + '/tables', dict(tableId='produce_listings', name='Produce listings',
                              rowSecurity=True, permissions=permissions))
columns = {
    'product': ('string', dict(size=80)),
    'contact': ('string', dict(size=24)),
    'condition': ('enum', dict(elements=['dry', 'wet'])),
    'price_unit': ('enum', dict(elements=['viss', 'tin'])),
    'price_mmk': ('integer', dict(min=1, max=1000000000)),
    'quantity_viss': ('float', dict(min=0.001, max=15000000)),
}
# Existing listings predate seller details. Require them on new app submissions.
seller_columns = {
    'seller_name': ('string', dict(size=80)),
    'photo_id': ('string', dict(size=36)),
    'stock_unit': ('enum', dict(elements=['viss', 'tin'])),
    'latitude': ('float', dict(min=-90, max=90)),
    'longitude': ('float', dict(min=-180, max=180)),
    'town_id': ('string', dict(size=64)),
}
columns.update(seller_columns)
for key, (kind, options) in columns.items():
    if not call(table + '/columns/' + key):
        call(table + '/columns/' + kind, dict(key=key, required=key not in seller_columns, **options))
photos = call(bucket)
assert photos['fileSecurity']
upload = 'create("users")'
if upload not in photos['$permissions']:
    settings = {key: photos[key] for key in [
        'name', 'fileSecurity', 'enabled', 'maximumFileSize', 'allowedFileExtensions',
        'compression', 'encryption', 'antivirus']}
    settings['permissions'] = photos['$permissions'] + [upload]
    call(bucket, settings, 'PUT')
for attempt in range(15):
    schema = call(table)
    states = {c['key']: c['status'] for c in schema['columns']}
    if all(states.get(k) == 'available' for k in columns):
        break
    time.sleep(2)
else:
    raise SystemExit(str(states))
photos = call(bucket)
for resource, security in [(schema, 'rowSecurity'), (photos, 'fileSecurity')]:
    print(resource['$id'], resource['$permissions'], resource[security])
    assert resource[security] and upload in resource['$permissions']
print(states)

# Upgrade legacy posts only when a single per-user delete grant identifies the seller.
from urllib.parse import urlencode

cursor = None
updated = 0
while True:
    queries = [dict(method='limit', values=[100])]
    if cursor:
        queries.append(dict(method='cursorAfter', values=[cursor]))
    params = urlencode([('queries[]', json.dumps(query)) for query in queries])
    rows = call(table + '/rows?' + params)['rows']
    for row in rows:
        grants = row['$permissions']
        owners = [g for g in grants if g.startswith('delete("user:')]
        if len(owners) == 1:
            edit = owners[0].replace('delete(', 'update(', 1)
            if edit not in grants:
                call(table + '/rows/' + row['$id'], dict(permissions=grants + [edit]), 'PATCH')
                updated += 1
    if len(rows) < 100:
        break
    cursor = rows[-1]['$id']
print('Existing listings upgraded:', updated)
