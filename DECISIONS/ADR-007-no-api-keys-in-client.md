# ADR-007: No API keys in Flutter app
- Status: Accepted
- Context: Client-embedded secrets risk exposure.
- Decision: Use Appwrite anonymous session auth and `--dart-define` for endpoint/project ID only; never ship secret API keys in the mobile app.
