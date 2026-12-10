import 'package:dl_news/data/tts/audio_out.dart';
import 'package:dl_news/data/tts/linux_audio_backend.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('initLinuxAudioBackend nunca lança (fallback se libmpv faltar)', () {
    expect(initLinuxAudioBackend, returnsNormally);
  });

  test('createAudioOut devolve uma saída de áudio', () async {
    final out = createAudioOut();
    expect(out, isA<AudioOut>());
    await out.dispose();
  });
}
