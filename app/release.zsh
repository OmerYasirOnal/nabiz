#!/bin/zsh
# GitHub sürümü: Developer ID ile derler, Apple noter onayı alır, zip ve sha256 üretir.
# GitHub'a hiçbir şey göndermez; taslak sürümü .github/workflows/release.yml açar.
#   ./release.zsh check [vX.Y]   sürüm, etiket ve CHANGELOG uyuşuyor mu
#   ./release.zsh notes          bu sürümün CHANGELOG bölümü
#   ./release.zsh                derle + noter onayı + build/release/Nabiz-X.Y.zip
# Noter kimliği: NABIZ_NOTARY_PROFILE (anahtar zinciri profili) ya da
# NABIZ_NOTARY_KEY (.p8 dosya yolu) + NABIZ_NOTARY_KEY_ID + NABIZ_NOTARY_ISSUER_ID.
set -euo pipefail
source_dir=${0:A:h}
fail() { print -u2 -- "$1"; exit 1; }

version=$(sed -n 's/^version=//p' "$source_dir/build.zsh")
[[ -n "$version" ]] || fail "build.zsh içinde version= satırı bulunamadı."

notes() {
  local text
  text=$(awk -v head="## $version" '
    /^## / { found = ($0 == head || index($0, head " ") == 1); next }
    found  { print }' "$source_dir/../CHANGELOG.md")
  [[ -n "${text//[[:space:]]/}" ]] || fail "CHANGELOG.md içinde $version bölümü yok."
  print -r -- "$text"
}

case ${1:-build} in
  check)
    [[ -z ${2:-} || $2 == "v$version" ]] || fail "Etiket $2, ama build.zsh sürümü $version (beklenen v$version)."
    notes >/dev/null
    unreleased=$(awk '/^## / { found = ($0 == "## Unreleased"); next } found' "$source_dir/../CHANGELOG.md")
    [[ -z "${unreleased//[[:space:]]/}" ]] \
      || fail "CHANGELOG.md içinde yayınlanmamış maddeler var: version= değerini yükseltip \"## Unreleased\" başlığını o sürüm yapın."
    print -r -- "$version"
    exit 0 ;;
  notes) notes; exit 0 ;;
  build) ;;
  *) fail "Kullanım: release.zsh [check [vX.Y] | notes]" ;;
esac

# Uzun derlemeden önce noter kimliği denetlenir.
if [[ -n ${NABIZ_NOTARY_PROFILE:-} ]]; then
  notary=(--keychain-profile "$NABIZ_NOTARY_PROFILE")
else
  [[ -f ${NABIZ_NOTARY_KEY:-} && -n ${NABIZ_NOTARY_KEY_ID:-} && -n ${NABIZ_NOTARY_ISSUER_ID:-} ]] \
    || fail "Noter kimliği yok: NABIZ_NOTARY_PROFILE ya da NABIZ_NOTARY_KEY, NABIZ_NOTARY_KEY_ID, NABIZ_NOTARY_ISSUER_ID verin."
  notary=(--key "$NABIZ_NOTARY_KEY" --key-id "$NABIZ_NOTARY_KEY_ID" --issuer "$NABIZ_NOTARY_ISSUER_ID")
fi

output_dir=${NABIZ_BUILD_DIR:-"$source_dir/build/release"}
app_path="$output_dir/Nabiz.app"
binary="$app_path/Contents/MacOS/Nabiz"
zip_name="Nabiz-$version.zip"
rm -f "$output_dir/$zip_name" "$output_dir/$zip_name.sha256"

NABIZ_RELEASE=1 NABIZ_BUILD_DIR="$output_dir" "$source_dir/build.zsh"

archs=" $(lipo -archs "$binary") "
[[ "$archs" == *" arm64 "* && "$archs" == *" x86_64 "* ]] || fail "İkili evrensel değil."
codesign --verify --strict "$app_path"
entitlements=$(codesign --display --entitlements - --xml "$app_path" 2>/dev/null)
[[ "$entitlements" == *com.apple.security.app-sandbox* && "$entitlements" != *get-task-allow* ]] \
  || fail "Sürüm imzasındaki entitlement'lar beklendiği gibi değil."
"$binary" --self-test

work=$(mktemp -d "$output_dir/notary.XXXXXX")
trap 'rm -rf "$work"' EXIT
ditto -c -k --keepParent "$app_path" "$work/upload.zip"
# notarytool reddedilen pakette de 0 ile çıkabilir; durum ayrıca okunur.
xcrun notarytool submit "$work/upload.zip" $notary --wait --output-format json > "$work/result.json" || true
notary_status=$(plutil -extract status raw "$work/result.json" 2>/dev/null || true)
if [[ "$notary_status" != Accepted ]]; then
  submission=$(plutil -extract id raw "$work/result.json" 2>/dev/null || true)
  [[ -z "$submission" ]] || xcrun notarytool log "$submission" $notary >&2 || true
  fail "Noter onayı alınamadı (durum: ${notary_status:-bilinmiyor})."
fi
xcrun stapler staple "$app_path"
spctl --assess --type execute "$app_path"
ditto -c -k --keepParent "$app_path" "$output_dir/$zip_name"
(cd "$output_dir" && shasum -a 256 "$zip_name" > "$zip_name.sha256")
print -r -- "$output_dir/$zip_name"
print -r -- "$output_dir/$zip_name.sha256"
