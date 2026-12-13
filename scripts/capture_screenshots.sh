#!/bin/bash
# 於已開機的 iOS 模擬器擷取 README 用的 App 畫面。
# 用法：scripts/capture_screenshots.sh [輸出資料夾]（需先安裝 com.mistoferas.app）
set -u
BID="com.mistoferas.app"
OUT="${1:-docs/screenshots}"
ONLY="${2:-}"
mkdir -p "$OUT"

xcrun simctl privacy booted grant location-always "$BID" 2>/dev/null
xcrun simctl status_bar booted override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 2>/dev/null

shot() {
  local name="$1"; shift
  if [[ -n "$ONLY" && "$name" != "$ONLY" ]]; then
    return 0
  fi
  local wait_sec=6
  if [[ "$1" == "--wait" ]]; then
    wait_sec="$2"
    shift 2
  fi
  xcrun simctl terminate booted "$BID" 2>/dev/null
  xcrun simctl launch booted "$BID" "$@" >/dev/null
  sleep "$wait_sec"
  xcrun simctl io booted screenshot --type=png "$OUT/$name.png" >/dev/null 2>&1
  sips --resampleWidth 540 "$OUT/$name.png" >/dev/null 2>&1
  echo "captured $name"
}

shot 01-explore-zh        --wait 8  -resetProgress -demoShowcase -dismissUnlock -historicalMap modern -appLanguage zh-Hant
shot 02-historical-map    --wait 14 -resetProgress -demoShowcase -dismissUnlock -historicalMap taiwan1904FortMap -appLanguage zh-Hant
shot 03-atlas-zh          -resetProgress -demoShowcase -dismissUnlock -historicalMap modern -openTab atlas -atlasSection catalog -appLanguage zh-Hant
shot 04-story-zh          -resetProgress -demoShowcase -dismissUnlock -historicalMap modern -openStory -appLanguage zh-Hant
shot 05-certificate-zh    -resetProgress -demoShowcase -dismissUnlock -historicalMap modern -openCertificate -appLanguage zh-Hant
shot 06-recap-zh          -resetProgress -recapShowcase -appLanguage zh-Hant
shot 07-theme-studio      -resetProgress -demoShowcase -dismissUnlock -historicalMap modern -openThemeStudio -appLanguage zh-Hant
shot 08-settings-language -resetProgress -demoShowcase -dismissUnlock -historicalMap modern -openDataSheet -appLanguage en
shot 09-story-ja          -resetProgress -demoShowcase -dismissUnlock -historicalMap modern -openStory -appLanguage ja
shot recap-01-entrance        -resetProgress -recapShowcase -recapEntranceOnly -appLanguage zh-Hant
shot recap-02-quarterly-cover -resetProgress -recapShowcase -recapPeriod quarter -recapGallery 1 -appLanguage zh-Hant
shot recap-03-footprint       -resetProgress -recapShowcase -recapPeriod annual -recapGallery 2 -appLanguage zh-Hant
shot recap-04-new-places      -resetProgress -recapShowcase -recapPeriod annual -recapGallery 4 -appLanguage zh-Hant
shot recap-05-rhythm          -resetProgress -recapShowcase -recapPeriod annual -recapGallery 7 -appLanguage zh-Hant
shot recap-06-poster          -resetProgress -recapShowcase -recapPeriod annual -recapGallery 11 -appLanguage zh-Hant

xcrun simctl status_bar booted clear 2>/dev/null
