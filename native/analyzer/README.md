# `native/analyzer`

Whole-track DSP analysis (tempo, key, energy, structure via autocorrelation — no ML) plus the log-mel and linear-STFT front ends that feed the Beat This! beat/downbeat and open-unmix vocal-separation ONNX models. The models themselves run through ONNX Runtime on the Kotlin side.
