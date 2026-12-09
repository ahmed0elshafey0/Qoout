#!/usr/bin/env bash
set -euo pipefail

project_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
package_dir="$project_root/packages/qcf_quran"
output_dir="$(dirname -- "$project_root")"
archive="$output_dir/Qoout_qcf_quran_inspection.zip"
report="$output_dir/Qoout_qcf_quran_inventory.txt"

if [[ ! -d "$package_dir" ]]; then
  printf 'لم أجد مجلد الحزمة المتوقع:\n%s\n' "$package_dir" >&2
  printf 'ضع السكريبت في جذر Qoout وتأكد من وجود packages/qcf_quran.\n' >&2
  exit 1
fi
if ! command -v zip >/dev/null 2>&1; then
  printf 'أداة zip غير موجودة. ثبّت zip ثم أعد تشغيل السكريبت.\n' >&2
  exit 1
fi

package_bytes="$(du -sb "$package_dir" | cut -f1)"
printf 'حزمة qcf_quran\nالمسار: packages/qcf_quran\nالحجم قبل الضغط: %s بايت\n\nالملفات مرتبة حسب المسار، مع الحجم وبصمة SHA-256\n' "$package_bytes" > "$report"

(
  cd "$project_root"
  find packages/qcf_quran -type f -print0 |
    sort -z |
    while IFS= read -r -d '' file; do
      bytes="$(stat -c '%s' "$file")"
      hash="$(sha256sum "$file" | cut -d ' ' -f1)"
      printf '%12s  %s  %s\n' "$bytes" "$hash" "$file"
    done
) >> "$report"

rm -f "$archive"
(
  cd "$project_root"
  find packages/qcf_quran -type f -print0 | sort -z | xargs -0 zip -q "$archive"
)

printf '\nتم إنشاء الملفات التالية:\n%s\n%s\n' "$archive" "$report"
printf '\nحجم ZIP: '
du -h "$archive" | cut -f1
printf 'بصمة ZIP SHA-256: '
sha256sum "$archive" | cut -d ' ' -f1
