# Third-party notices

MINDSTORM's own code is licensed under Apache-2.0 (see LICENSE). The components below keep their own licences and were NOT relicensed.

| Component | Author | Licence | Source | Where |
|---|---|---|---|---|
| whisper.cpp / ggml (v1.9.6, CPU part only) | The ggml authors | MIT | https://github.com/ggml-org/whisper.cpp | vendored in `app/src/main/cpp/whisper.cpp/` (own LICENSE kept) |
| whisper.cpp official xcframework (v1.8.7) | The ggml authors | MIT | https://github.com/ggml-org/whisper.cpp | `ios/Packages/Whisper` |
| OpenAI Whisper models (ggml format) | OpenAI | MIT | https://huggingface.co/ggerganov/whisper.cpp | downloaded by the user, not bundled |
| Vosk API (vosk-android) | Alpha Cephei | Apache-2.0 | https://github.com/alphacep/vosk-api | Gradle dependency |
| JNA | JNA contributors | Apache-2.0 / LGPL-2.1 | https://github.com/java-native-access/jna | Gradle dependency |
| AndroidX, Jetpack Compose, Kotlin, kotlinx.coroutines | Google / JetBrains | Apache-2.0 | - | Gradle dependencies |

See also NOTICE.
