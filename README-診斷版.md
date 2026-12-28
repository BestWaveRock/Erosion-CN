# Notice Disable 診斷版（唯讀）

目標裝置：iPhone 13 Pro（MLT83LL/A）、iOS 27.0 Beta 2（24A5370h）。
基底：[Kianuni/Erosion-CN](https://github.com/Kianuni/Erosion-CN)（GPL-3.0），
clone 時 HEAD `171834baf376068268feb38ea15b7ac4afb7092f`（2026-12-28）。
本診斷版只新增一個唯讀頁面，不寫入任何系統檔案，也沒有在真機測試過。

## 這版做什麼

「功能修改 → 診斷與擴展工具 → Beta 提醒診斷（唯讀）」頁面會：

1. 用 Erosion 既有的沙盒逃逸授權（`wq.grantAccessAsync(..., requireWrite: false)`；
   注意 `/private/var/mobile/Library/Preferences` 這類非容器路徑在現行源碼中
   會自動走 Splork/hotd0g 通道，不是 worse_query）取得唯讀存取。
2. 列出 Preferences 目錄中檔名含關鍵字的 plist，並逐一檢查候選檔案：
   `.GlobalPreferences.plist`、`com.apple.springboard.plist`、
   `com.apple.SoftwareUpdate.plist` 等 softwareupdate 相關 domain、
   以及 MobileGestalt 快取 plist。
3. 遞迴找出鍵名含 `beta / expir / update / seed / developer`（不分大小寫）
   的鍵與值，並報告每個檔案 exists / readable / writable（僅檢查，不試寫）、
   大小、頂層鍵數。
4. 產生純文字報告，可分享或複製。報告可能包含裝置設定值，分享前請自行檢查，
   不要公開序號等識別資訊（報告本身不含序號）。

判讀：若找到疑似 gate 的鍵，下一步才會在備份保護下逐一測試寫入；
若完全沒有候選鍵，代表偏好開關路線可能不存在，需重新評估。

## 簽名與安裝（個人開發者證書側載）

CI 產出的是**未簽名** IPA，必須用你自己的個人開發者證書簽名後才能安裝：

- **Bundle ID**：工程預設 `com.jbdotparty.Erosion`。個人證書通常需要改成
  你證書允許的 Bundle ID（例如 `com.<你的名字>.Erosion`）；改 Bundle ID 本身
  不影響診斷邏輯，但見下一條 App Group。
- **App Group（關鍵）**：`Erosion/Erosion.entitlements` 宣告
  `group.com.jbdotparty.Erosion.WQ`。Erosion 的授權通道需要至少一個
  **可開啟的 App Group**。簽名工具（SideStore / AltStore / Feather 等）
  必須保留 App Groups 權限；若你的證書/描述檔只能用
  `group.<你的 Bundle ID>` 這種形式，源碼的 `getAppGroup()` 會自動優先
  選 `group.` + Bundle ID，其次才是預設值，所以請確保簽名後的
  entitlements 裡至少有其中一個、且與描述檔一致。
- 簽名時不要勾選會剝除 entitlements 的選項；若工具提供
  「保留 App Group / 使用證書 Bundle ID」類選項，請開啟。
- 安裝後若診斷頁報告 `Openable App Group: false` 或 grant 失敗，
  先檢查簽名是否保留了 App Group，而不是改診斷程式碼。
- 免費個人證書簽名一般 7 天到期，需定期重簽（以你的側載工具為準）。

## 建置

- GitHub Actions：`.github/workflows/build-diagnostic.yml`
  （macos runner、`xcodebuild`、`CODE_SIGNING_ALLOWED=NO`，
  打包前以 ldid/codesign 嵌入 `Erosion.entitlements`）。
  倉庫原有的 `build.yml` + `ipabuild.sh` 流程同樣可用。
- 本地 Mac：把補丁套用後直接用 Xcode 開 `Erosion.xcodeproj`，
  選你的個人團隊簽名即可（工程使用檔案系統同步群組，
  新增的 Swift 檔放進 `Erosion/` 下會自動納入 target）。

## 授權

本專案為 GPL-3.0。診斷版新增檔案同樣以 GPL-3.0 釋出，
分發 IPA 時須提供對應源碼。原倉庫 `LICENSE` 保持不變。
