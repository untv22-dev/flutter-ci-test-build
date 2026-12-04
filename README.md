# Universe synthetic cloud build evaluation

This public repository contains synthetic code only. It has no Universe application sources, production configuration, signing keys, or service credentials.

The manual benchmark uses standard `ubuntu-24.04` GitHub-hosted runners. It builds a minimal Android application with an ARM64 C/JNI library under JDK 17 and 21, then a generated Flutter 3.47.8 application under JDK 21. Gradle is pinned to 9.3.1, AGP to 9.1.1, Android SDK to 37.0, and NDK to r28c (28.2.13676358).

Each job records hardware, free disk, first and incremental build times, APK hashes, ARM64 ELF validation, signature verification, and cross-job cache hits. A second manual run tests restored dependency caches on fresh machines. This is build verification; no device runtime test is implied.

There are no scheduled workflows, paid runners, deployment steps, production secrets, or InstaBox commands. Artifacts expire after one day. Caches contain only synthetic build dependencies. Public runner measurements do not predict private runner performance.
