#!/bin/sh
# Builds omt_bench against libomt, libvmx and the NDI SDK. Paths are this server's /scratch copies:
# OMT=<folder with libomt.h, libomt.so, libvmx.so>, NDI=<NDI SDK folder with include/ and lib/>.
set -e
OMT=${OMT:-/scratch/work/omt-eval/build}
NDI=${NDI:-/scratch/work/ndi-sdk}
cc -O2 -Wall -o "${OUT:-$OMT/omt_bench}" "$(dirname "$0")/omt_bench.c" -I"$OMT" -I"$NDI/sdk/NDI SDK for Linux/include" \
  -L"$OMT" -L"$NDI/lib" -lomt -lvmx -l:libndi.so.6 -lm -Wl,-rpath,"$OMT:$NDI/lib"
