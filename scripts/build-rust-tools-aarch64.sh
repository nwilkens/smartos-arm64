#!/bin/bash
#
# This file and its contents are supplied under the terms of the
# Common Development and Distribution License ("CDDL"), version 1.0.
# You may only use this file in accordance with the terms of version
# 1.0 of the CDDL.
#
# A full copy of the text of the CDDL should have accompanied this
# source.  A copy of the CDDL is also available via the Internet at
# http://www.illumos.org/license/CDDL.
#

#
# Copyright 2026 Edgecast Cloud LLC.
#

#
# Cross-build the smartos-live src/rust workspace for aarch64-unknown-illumos
# on an x86_64 illumos host and collect the binaries in out/aarch64.
#
# Prerequisites (not installed by this script):
#   - rustup toolchain 1.94.1 with the rust-src component, installed with
#       RUSTUP_HOME=$TOP/toolchain/rustup CARGO_HOME=$TOP/toolchain/cargo \
#         sh rustup-init.sh -y --no-modify-path --profile minimal \
#         --default-toolchain 1.94.1 -c rust-src
#   - the arm64-gate cross gcc and sysroot (CROSS and SYSROOT below)
#
# aarch64-unknown-illumos is a tier 3 target with no prebuilt std, so std is
# built from rust-src with -Zbuild-std. RUSTC_BOOTSTRAP=1 lets the stable
# 1.94.1 compiler accept that flag.
#
# Usage: build-aarch64.sh [path to src/rust]
#
set -o errexit -o pipefail -o nounset

TOP=${TOP:-/build/smartos-rust}
SRC=${1:-$TOP/src/src/rust}
JOBS=${JOBS:-8}
TOOLCHAIN=${TOOLCHAIN:-1.94.1}
TARGET=aarch64-unknown-illumos
CROSS=${CROSS:-/build/arm64-gate/build/cross}
SYSROOT=${SYSROOT:-/build/arm64-gate/build/sysroot}
TRIPLE=aarch64-unknown-solaris2.11
OUT=${OUT:-$TOP/out/aarch64}

export RUSTUP_HOME=$TOP/toolchain/rustup
export CARGO_HOME=$TOP/toolchain/cargo
export RUSTUP_TOOLCHAIN=$TOOLCHAIN
export CARGO_TARGET_DIR=${CARGO_TARGET_DIR:-$TOP/target}
export TMPDIR=$TOP/tmp
export PATH=$CARGO_HOME/bin:/usr/bin:/usr/sbin:/sbin:/opt/ooce/bin:/usr/gnu/bin

export RUSTC_BOOTSTRAP=1
export CARGO_TARGET_AARCH64_UNKNOWN_ILLUMOS_LINKER=$CROSS/bin/$TRIPLE-gcc
export CARGO_TARGET_AARCH64_UNKNOWN_ILLUMOS_RUSTFLAGS="-C link-arg=--sysroot=$SYSROOT"
export CC_aarch64_unknown_illumos=$CROSS/bin/$TRIPLE-gcc
export CXX_aarch64_unknown_illumos=$CROSS/bin/$TRIPLE-g++
export AR_aarch64_unknown_illumos=$CROSS/bin/$TRIPLE-ar
export CFLAGS_aarch64_unknown_illumos="--sysroot=$SYSROOT"
export CXXFLAGS_aarch64_unknown_illumos="--sysroot=$SYSROOT"

mkdir -p "$TMPDIR" "$OUT"
cd "$SRC"

rustc -vV
cargo -vV

cargo build --release --locked --target $TARGET -j "$JOBS" \
    -Zbuild-std=std,panic_abort "${@:2}"

REL=$CARGO_TARGET_DIR/$TARGET/release
rm -f "$OUT"/*
for f in "$REL"/*; do
	[[ -f $f && -x $f && $f != *.* ]] || continue
	cp "$f" "$OUT/"
done
cd "$OUT"
digest -v -a sha256 * > SHA256SUMS.tmp
mv SHA256SUMS.tmp SHA256SUMS
cat SHA256SUMS
