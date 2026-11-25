#!/bin/sh

# [TEMP] libui loads the vendor gralloc mapper (mapper.pixel.so) by bare name
# through android_load_sphal_library(). That library lives in /vendor/lib64/hw,
# but the hybris linker does not find it via the generated linkerconfig, so
# point it there explicitly.
#
# [TEMP] Drop this file once we work out why the sphal namespace search paths
# in linkerconfig do not cover /vendor/${LIB}/hw.
export HYBRIS_LD_LIBRARY_PATH=/vendor/lib64/hw
