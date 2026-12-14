abstract class SpeechToText {
  Future<String> transcribe(String audioPath);
}

class FakeSpeechToText implements SpeechToText {
  @override
  Future<String> transcribe(String audioPath) async {
    return 'မိုးရွာနိုင်ခြေ ဘယ်လောက်လဲ';
  }
}
