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

# Builds libacl with the freshly built toolchain and installs it into the sysroot.
# Only the library, its two headers and the license texts are installed.
# The command-line tools are GPL-2.0-only and libattr is only a build prerequisite, so neither is installed.

: "${CT_PREFIX:?Please set CT_PREFIX to the Crosstool-NG output directory}"
: "${TARGET_TRIPLET:?Please set TARGET_TRIPLET to the target triplet}"

ATTR_VERSION="2.5.2"
ATTR_SHA256="f2e97b0ab7ce293681ab701915766190d607a1dba7fae8a718138150b700a70b"
ACL_VERSION="2.4.0"
ACL_SHA256="e661131456d2708a01c614a0f400e11d7d1bfaeb6f3e74b75bb980b72f0161a3"
SAVANNAH="https://download.savannah.nongnu.org/releases"

DOWNLOADS="${PWD}/output/downloads"
WORK="${PWD}/output/libacl_${TARGET_TRIPLET}"
TOOLCHAIN="${CT_PREFIX}/${TARGET_TRIPLET}"
SYSROOT="${TOOLCHAIN}/${TARGET_TRIPLET}/sysroot"
LICENSES="${TOOLCHAIN}/share/licenses/acl"

export PATH="${TOOLCHAIN}/bin:${PATH}"

function fetch() {
  local file="${DOWNLOADS}/$1"
  if [ ! -f "${file}" ]; then
    wget -q -O "${file}.part" "$2"
    mv "${file}.part" "${file}"
  fi
  echo "$3  ${file}" | sha256sum -c -
}

# Usage: build <name> <version> <stage dir> [extra configure args...]
function build() {
  local name=$1 version=$2 stage=$3
  shift 3
  local src="${WORK}/${name}-${version}"
  mkdir -p "${src}"
  tar -xf "${DOWNLOADS}/${name}-${version}.tar.xz" --strip-components=1 -C "${src}"
  (
    cd "${src}"
    ./configure \
      --host="${TARGET_TRIPLET}" \
      --prefix=/usr \
      --libdir=/usr/lib \
      --enable-static \
      --enable-shared \
      --disable-nls \
      CFLAGS="-O2 -fPIC" \
      "$@"
    make -j"$(nproc)"
    make DESTDIR="${stage}" install
  )
}

mkdir -p "${DOWNLOADS}"
rm -rf "${WORK}"
mkdir -p "${WORK}"

fetch "attr-${ATTR_VERSION}.tar.xz" "${SAVANNAH}/attr/attr-${ATTR_VERSION}.tar.xz" "${ATTR_SHA256}"
fetch "acl-${ACL_VERSION}.tar.xz" "${SAVANNAH}/acl/acl-${ACL_VERSION}.tar.xz" "${ACL_SHA256}"

ATTR_STAGE="${WORK}/attr_stage"
ACL_STAGE="${WORK}/acl_stage"

# acl's configure needs attr/error_context.h from libattr.
build attr "${ATTR_VERSION}" "${ATTR_STAGE}"
build acl "${ACL_VERSION}" "${ACL_STAGE}" CPPFLAGS="-I${ATTR_STAGE}/usr/include"

install -d "${SYSROOT}/usr/include/sys" "${SYSROOT}/usr/include/acl" "${SYSROOT}/usr/lib" "${LICENSES}"
install -m 644 "${ACL_STAGE}/usr/include/sys/acl.h" "${SYSROOT}/usr/include/sys/acl.h"
install -m 644 "${ACL_STAGE}/usr/include/acl/libacl.h" "${SYSROOT}/usr/include/acl/libacl.h"
install -m 644 "${ACL_STAGE}/usr/lib/libacl.a" "${SYSROOT}/usr/lib/libacl.a"
cp -P "${ACL_STAGE}"/usr/lib/libacl.so* "${SYSROOT}/usr/lib/"
install -m 644 "${WORK}/acl-${ACL_VERSION}/doc/COPYING" "${LICENSES}/COPYING"
install -m 644 "${WORK}/acl-${ACL_VERSION}/doc/COPYING.LGPL" "${LICENSES}/COPYING.LGPL"

# Smoke test: both the static and the shared library link against the sysroot.
printf '#include <sys/acl.h>\nint main(void) { return acl_init(1) == 0; }\n' > "${WORK}/smoke.c"
"${TARGET_TRIPLET}-gcc" "${WORK}/smoke.c" -o "${WORK}/smoke_static" -l:libacl.a
"${TARGET_TRIPLET}-gcc" "${WORK}/smoke.c" -o "${WORK}/smoke_shared" -lacl

rm -rf "${WORK}"
