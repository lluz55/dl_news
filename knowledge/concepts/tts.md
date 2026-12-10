---
type: architecture-decision
---

# Leitura em voz alta (TTS) (#3)

## Decisão

Voz **offline** (SPEC §10: nada de nuvem de TTS enviando o texto lido a
terceiros). Dois motores atrás de `TtsEngine`
(`app/lib/domain/tts/tts_controller.dart`):

| Motor | Onde | Notas |
|-------|------|-------|
| **Sistema** (padrão/fallback) | Android/Web: `flutter_tts`; Linux: `spd-say`/`espeak-ng` | Qualidade varia. É usado também enquanto o Kokoro não foi baixado e **sempre na Web**. |
| **Kokoro int8** (opt-in) | Android/Linux via `sherpa_onnx` em **isolate** de longa duração | Baixado sob demanda do Hugging Face (`csukuangfj/kokoro-int8-multi-lang-v1_0`, ~130 MB, Apache-2.0) **com aviso**; nunca vai no APK. Vozes pt-BR: `pf_dora` (sid 42), `pm_alex` (43), `pm_santa` (44). |

- `TtsController` quebra o texto em trechos (`splitSentences`), lê um a um e
  permite pausar/continuar/pular. Pausar para o trecho atual e retoma dele.
- Reprodução do WAV do Kokoro: `just_audio` (Android) e, no Linux, `just_audio`
  com o backend `just_audio_media_kit` (libmpv; `LinuxAudioOut`). Se o backend
  não registrar ou a libmpv não carregar, cai no utilitário do SO
  (`pw-play`/`paplay`/`aplay`; `ProcessAudioOut`). Init só no Linux em
  `initLinuxAudioBackend()` (`app/lib/data/tts/linux_audio_backend.dart`),
  chamado no `main`.
- Download **sem dependência de descompactação**: lista a árvore do repo pela
  API do HF e baixa só `model.int8.onnx`, `voices.bin`, `tokens.txt` e
  `espeak-ng-data/` (retomável por arquivo).
- **`sherpa_onnx` fixado em `^1.13`**: a série 2.x ignora o `dataDir` do
  espeak-ng no Kokoro (só lexicon), o que quebraria o pt-BR.
- Prefs (`tts_engine`, `tts_voice`, `tts_speed`, `tts_kokoro_ack`) em
  `app_preferences` (schema v16). Telas: Configurações → "Leitura em voz
  alta"; botão "Ouvir" no leitor RSS e nos digests ([llm-summaries.md](llm-summaries.md)).

## Pendências

- Não verificado em dispositivo: síntese real do Kokoro (ids de voz, latência)
  e o APK com `sherpa_onnx` (medir com `scripts/check-apk-size.sh`).
- Linux: `just_audio_media_kit` + `media_kit_libs_linux` (aprovadas em
  2026-12-10) tocam podcast e Kokoro dentro do app; sem libmpv o podcast abre
  no player do sistema. Ver `pubspec.yaml` e nota de ambiente Nix no log.

## Validação da voz (2026-12-10)

Amostras pt-BR (`pf_dora`, `pm_alex`, `pm_santa`) geradas com o modelo
`kokoro-int8-multi-lang-v1_0` via `sherpa-onnx-offline-tts --kokoro-lang=pt-br`
foram **aprovadas pelo usuário** como aceitáveis. Decisão: Kokoro também no
Android; custo ~27 MB/ABI (onnxruntime + sherpa) aceito — orçamento do APK
subiu para 70 MB (`scripts/check-apk-size.sh`). Release arm64 medido: 64,3 MB.
Share target exigiu `platforms-android-37-0` no flake e `compileSdk = 37`
(aplicado por `scripts/patch-android-manifest.sh`).
