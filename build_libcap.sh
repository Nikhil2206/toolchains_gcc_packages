#!/bin/bash
set -euo pipefail

# *******************************************************************************
# Copyright (c) 2026 Contributors to the Eclipse Foundation
#
# See the NOTICE file(s) distributed with this work for additional
# information regarding copyright ownership.
#
# This program and the accompanying materials are made available under the
# terms of the Apache License Version 2.0 which is available at
# https://www.apache.org/licenses/LICENSE-2.0
#
# SPDX-License-Identifier: Apache-2.0
# *******************************************************************************

: "${CT_PREFIX:?Please set CT_PREFIX to the Crosstool-NG output directory}"
: "${TARGET_TRIPLET:?Please set TARGET_TRIPLET to the target triplet}"

LIBCAP_VERSION="2.78"
LIBCAP_SHA256="0d621e562fd932ccf67b9660fb018e468a683d7b827541df27813228c996bb11"
URL_BASE="https://kernel.org/pub/linux/libs/security/linux-privs/libcap2"

DOWNLOADS="${PWD}/output/downloads"
WORK="${PWD}/output/libcap_${TARGET_TRIPLET}"
SYSROOT="${CT_PREFIX}/${TARGET_TRIPLET}/sysroot"
LICENSES="${CT_PREFIX}/share/licenses/libcap"

export PATH="${CT_PREFIX}/bin:${PATH}"

mkdir -p "${DOWNLOADS}"
rm -rf "${WORK}"
mkdir -p "${WORK}"

ARCHIVE="${DOWNLOADS}/libcap-${LIBCAP_VERSION}.tar.xz"
if [ ! -f "${ARCHIVE}" ]; then
  wget -q -O "${ARCHIVE}.part" "${URL_BASE}/libcap-${LIBCAP_VERSION}.tar.xz"
  mv "${ARCHIVE}.part" "${ARCHIVE}"
fi
echo "${LIBCAP_SHA256}  ${ARCHIVE}" | sha256sum -c -

SOURCE="${WORK}/libcap-${LIBCAP_VERSION}"
mkdir -p "${SOURCE}"
tar -xf "${ARCHIVE}" --strip-components=1 -C "${SOURCE}"

MAKE_ARGS=(
  "CROSS_COMPILE=${TARGET_TRIPLET}-"
  "BUILD_CC=cc"
  "BUILD_LD=cc"
  "SHARED=yes"
  "PTHREADS=no"
  "PAM_CAP=no"
  "GOLANG=no"
  "USE_GPERF=no"
  "COPTS=-O2 -fPIC"
  "prefix=/usr"
  "lib=lib"
)

make -C "${SOURCE}/libcap" "${MAKE_ARGS[@]}" -j"$(nproc)"
make -C "${SOURCE}/libcap" "${MAKE_ARGS[@]}" "DESTDIR=${SYSROOT}" install-cap

install -d "${LICENSES}"
install -m 644 "${SOURCE}/License" "${LICENSES}/License"

printf '#include <sys/capability.h>\nint main(void) { cap_t value = cap_get_proc(); return value == 0 ? 1 : cap_free(value); }\n' > "${WORK}/smoke.c"
"${TARGET_TRIPLET}-gcc" "${WORK}/smoke.c" -o "${WORK}/smoke_static" -l:libcap.a
"${TARGET_TRIPLET}-gcc" "${WORK}/smoke.c" -o "${WORK}/smoke_shared" -lcap
"${TARGET_TRIPLET}-gcc" -fPIC -shared "${WORK}/smoke.c" -Wl,--whole-archive -l:libcap.a -Wl,--no-whole-archive -o "${WORK}/smoke_static_shared.so"

rm -rf "${WORK}"