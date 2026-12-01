#!/usr/bin/env bash
# Reproduktas la orajn fiksojn kaj komparas ilin kun `docs/FIKSAĴOJ.md`
# (D03, D07). La haketo kovras nur la videblajn pikselojn en la kanala ordo
# ARGB.
#
# Uzo:
#   bash tools/haketi.sh --kontroli
#   bash tools/haketi.sh --skribi
#   bash tools/haketi.sh --paritateco
set -euo pipefail
cd "$(dirname "$0")/.."

dosiero="docs/FIKSAĴOJ.md"
fiksoj=(
    "plena-ortangulo"
    "klipita-ortangulo"
    "kadro-malhela-normala"
    "kadro-malhela-ŝveba"
    "kadro-malhela-premata"
    "kadro-hela-normala"
    "kadro-hela-ŝveba"
    "kadro-hela-premata"
    "titolo-malhela-normala"
    "titolo-malhela-ŝveba"
    "titolo-malhela-premata"
    "titolo-hela-normala"
    "titolo-hela-ŝveba"
    "titolo-hela-premata"
)
modo="${1:---kontroli}"
hodiau=$(date +%F)

kalkuli_binaraĵon() {
    "$1" "$2" | sha256sum | cut -d' ' -f1
}

konstrui_x86_64() {
    cargo build --quiet --release --example haketi
}

konstrui_arm64() {
    command -v clang >/dev/null || {
        echo "haketi: clang necesas por la arm64-krucligo" >&2
        return 1
    }
    command -v ld.lld >/dev/null || {
        echo "haketi: ld.lld necesas por la arm64-krucligo" >&2
        return 1
    }
    command -v qemu-aarch64 >/dev/null || {
        echo "haketi: qemu-aarch64 necesas por la arm64-rulado" >&2
        return 1
    }
    rustup target list --installed | grep -qx 'aarch64-unknown-linux-musl' || {
        echo "haketi: instalu la Rust-celon aarch64-unknown-linux-musl" >&2
        return 1
    }
    RUSTFLAGS='-C linker=clang -C link-arg=--target=aarch64-unknown-linux-musl -C link-arg=-fuse-ld=lld -C link-arg=-Wno-unused-command-line-argument' \
        cargo build --quiet --release --example haketi --target aarch64-unknown-linux-musl
}

dokumentita_hash() {
    awk -v n="$1" -F'|' '
        $2 ~ ("`" n "`") { gsub(/[ `\t]/, "", $4); print $4; exit }
    ' "$dosiero"
}

case "$modo" in
    --kontroli)
        konstrui_x86_64
        binaro="target/release/examples/haketi"
        fiasko=0
        for nomo in "${fiksoj[@]}"; do
            hash=$(kalkuli_binaraĵon "$binaro" "$nomo")
            dokumentita=$(dokumentita_hash "$nomo")
            if [ -z "$dokumentita" ]; then
                echo "haketi: mankas linio por $nomo en $dosiero" >&2
                fiasko=1
            elif [ "$hash" = "$dokumentita" ]; then
                echo "haketi: $nomo (bone)"
            else
                echo "haketi: $nomo malkongruas (kalkulita $hash, dokumentita $dokumentita)" >&2
                fiasko=1
            fi
        done
        exit "$fiasko"
        ;;
    --paritateco)
        konstrui_x86_64
        konstrui_arm64
        x86_64="target/release/examples/haketi"
        arm64="target/aarch64-unknown-linux-musl/release/examples/haketi"
        fiasko=0
        for nomo in "${fiksoj[@]}"; do
            x86_hash=$(kalkuli_binaraĵon "$x86_64" "$nomo")
            arm_hash=$(qemu-aarch64 "$arm64" "$nomo" | sha256sum | cut -d' ' -f1)
            dokumentita=$(dokumentita_hash "$nomo")
            if [ "$x86_hash" != "$arm_hash" ]; then
                echo "paritateco: $nomo malsamas (x86_64 $x86_hash; arm64 $arm_hash)" >&2
                fiasko=1
            elif [ "$x86_hash" != "$dokumentita" ]; then
                echo "paritateco: $nomo ambaŭ malsamas de la dokumentita haketo ($x86_hash; dokumentita $dokumentita)" >&2
                fiasko=1
            else
                echo "paritateco: $nomo (x86_64 = arm64 = dokumentita)"
            fi
        done
        exit "$fiasko"
        ;;
    --skribi)
        konstrui_x86_64
        for nomo in "${fiksoj[@]}"; do
            hash=$(kalkuli_binaraĵon "target/release/examples/haketi" "$nomo")
            if ! awk -v n="$nomo" -v d="$hodiau" -v h="$hash" '
                $0 ~ ("^\\| `" n "` \\|") {
                    print "| `" n "` | " d " | `" h "` |"
                    trovita = 1
                    next
                }
                { print }
                END { if (!trovita) exit 3 }
            ' "$dosiero" > "$dosiero.nova"; then
                rm -f "$dosiero.nova"
                echo "haketi: mankas linio por $nomo en $dosiero" >&2
                exit 1
            fi
            mv "$dosiero.nova" "$dosiero"
            echo "haketi: skribita $nomo $hash"
        done
        ;;
    *)
        echo "uzo: bash tools/haketi.sh [--kontroli|--skribi|--paritateco]" >&2
        exit 2
        ;;
esac
