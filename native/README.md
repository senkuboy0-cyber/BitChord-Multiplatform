# `native`

The C/C++ DSP tree compiled into the Android app by `app/src/main/cpp/CMakeLists.txt`: tempo/key/energy analysis, log-mel and vocal-separation spectrogram front ends for the ONNX models, the loop-mix transition renderer, the FFmpeg JNI bridge and the vendored Signalsmith libraries. Nothing in here is used by iOS (AVPlayer handles its own decoding), so the CMake wiring remains Android-only.
