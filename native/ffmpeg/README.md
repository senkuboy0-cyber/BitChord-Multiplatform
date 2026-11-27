# `native/ffmpeg`

The librempeg FFmpeg JNI bridge (`ffmpeg_jni.cc`) plus `build.sh`, which builds `libffmpegJNI.so` for the ABIs the app ships. The prebuilt `.so` files are committed under `app/src/main/jniLibs`, so a checkout does not need this script to build the app; it is only run when the decoder set changes (ALAC, AC-4, E-AC-3, TrueHD, DTS).
