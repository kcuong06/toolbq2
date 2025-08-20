# Tool BQ — Actions READY

## Upload to GitHub
- Push toàn bộ thư mục này lên repo GitHub.

## Secrets (Repo → Settings → Secrets → Actions)
- ASC_ISSUER_ID = Issuer ID (App Store Connect)
- ASC_KEY_ID = Key ID
- ASC_API_KEY_P8 = nội dung file .p8 (dán toàn bộ vào)
- (optional) PLIST_WORKER_BASE_URL = https://toolbq-worker.<account>.workers.dev

## Run
- Vào tab Actions → chọn workflow "Build iOS (Tool BQ)" → Run workflow.
- Artifacts có file .ipa; nếu có bước upload TestFlight, xem ở App Store Connect → TestFlight.

## Ad-Hoc
- Đổi ExportOptions method thành "ad-hoc" trong workflow.
- Cần provisioning profile chứa UDID; khuyến nghị dùng Appcircle cho Ad-Hoc nếu chưa rành provisioning.
