# `native/onnxruntime`

Build tooling for the trimmed ONNX Runtime AARs: `build.sh` produces minimal runtimes with `required_operators.config`, `opconfig.py` maps the operator set, and `parity.c`/`parity.sh` check the trimmed runtime behaves like the full one.
