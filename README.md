# WhatAp dSYM Upload Plugin for iOS / Xcode

Xcode Archive 빌드 후 생성되는 `.dSYM` 파일을 WhatAp 서버에 자동 업로드하는 셸 스크립트 + fastlane 액션입니다. 배포된 iOS 앱에서 발생한 크래시 스택트레이스를 WhatAp가 심볼화(symbolicate)할 수 있도록 dSYM을 수집합니다.

---

## 1. 개요

- **무엇을 하나**: Release 빌드에서 생성된 `.dSYM` 디렉토리를 zip으로 압축하여 WhatAp `/open/api/pcode/{pcode}/dsym/upload` 엔드포인트에 업로드합니다.
- **언제 동작하나**: Xcode Build Phase의 "Run Script"로 등록하면 Archive 직후 자동 실행되며, `CONFIGURATION=Release`일 때만 업로드합니다(Debug는 skip).
- **왜 필요한가**: App Store로 배포된 앱은 바이너리가 스트립되어 크래시 로그에 심볼 정보가 없습니다. 빌드 시점에 생성된 dSYM이 있어야 크래시 주소를 함수/파일/라인 번호로 복원할 수 있습니다.

---

## 2. 설치 방법

### 2.1 스크립트 복사

```bash
# 프로젝트 루트 기준
mkdir -p scripts
curl -fsSL <raw-url>/whatap-dsym-upload.sh -o scripts/whatap-dsym-upload.sh
chmod +x scripts/whatap-dsym-upload.sh
```

또는 저장소를 clone 후 `whatap-dsym-upload.sh`를 `${SRCROOT}/scripts/`에 복사합니다.

### 2.2 Xcode Build Phase 등록

1. Xcode에서 타겟 선택 → **Build Phases** 탭
2. 좌측 상단 **+** → **New Run Script Phase**
3. 이름을 "Upload dSYM to WhatAp"로 변경
4. 스크립트 내용:

```bash
"${SRCROOT}/scripts/whatap-dsym-upload.sh" \
    --api-url  "https://service.whatap.io" \
    --pcode    "${WHATAP_PCODE}" \
    --api-token "${WHATAP_API_TOKEN}"
```

5. "Based on dependency analysis" 체크 해제 (항상 실행되도록)
6. Input Files에 `$(DWARF_DSYM_FOLDER_PATH)/$(DWARF_DSYM_FILE_NAME)` 추가 권장

### 2.3 fastlane 액션 등록 (선택)

```bash
mkdir -p fastlane/actions
cp fastlane/actions/whatap_upload_dsym.rb <프로젝트>/fastlane/actions/
```

---

## 3. 설정 옵션

| 옵션 (CLI) | 환경 변수 | 필수 | 설명 |
|---|---|---|---|
| `--api-url URL` | `WHATAP_API_URL` | ✅ | WhatAp API base URL (예: `https://service.whatap.io`) |
| `--pcode CODE` | `WHATAP_PCODE` | ✅ | WhatAp 프로젝트 코드 (숫자) |
| `--api-token TOKEN` | `WHATAP_API_TOKEN` | ✅ | `x-whatap-token` 헤더로 전송되는 API 토큰 |
| `--app-version VER` | `WHATAP_APP_VERSION` | ❌ | 앱 버전. 미지정 시 `$MARKETING_VERSION` → `Info.plist`의 `CFBundleShortVersionString` → `"unknown"` 순으로 결정 |
| `--dsym-path PATH` | — | ❌ | `.dSYM` 디렉토리 경로. 미지정 시 `$DWARF_DSYM_FOLDER_PATH/$DWARF_DSYM_FILE_NAME` 사용 |
| `--force` | — | ❌ | `CONFIGURATION` 값과 무관하게 항상 업로드 |
| `--verbose` | — | ❌ | curl `-v` 출력 (디버깅용) |
| `-h`, `--help` | — | ❌ | 사용법 출력 |

---

## 4. 사용 예시

### 4.1 기본 (Xcode Build Phase)

```bash
"${SRCROOT}/scripts/whatap-dsym-upload.sh" \
    --api-url  "https://service.whatap.io" \
    --pcode    "1234" \
    --api-token "YOUR_WHATAP_TOKEN"
```

### 4.2 CI/CD (환경 변수)

GitHub Actions, Bitrise 등에서 토큰을 Secret으로 관리:

```yaml
# .github/workflows/ios-release.yml
env:
  WHATAP_API_URL:   https://service.whatap.io
  WHATAP_PCODE:     ${{ secrets.WHATAP_PCODE }}
  WHATAP_API_TOKEN: ${{ secrets.WHATAP_API_TOKEN }}

steps:
  - run: xcodebuild archive ...
  - run: ./scripts/whatap-dsym-upload.sh --force   # Release 체크 우회
```

빌드 스크립트에서는 인자 없이 호출만 하면 환경변수를 읽어 업로드합니다.

### 4.3 fastlane lane

```ruby
# fastlane/Fastfile
lane :release do
  build_app(scheme: "MyApp", export_method: "app-store")

  whatap_upload_dsym(
    api_url:     "https://service.whatap.io",
    pcode:       ENV["WHATAP_PCODE"],
    api_token:   ENV["WHATAP_API_TOKEN"],
    app_version: get_version_number,
    dsym_path:   lane_context[SharedValues::DSYM_OUTPUT_PATH]
  )

  upload_to_app_store
end
```

### 4.4 특정 dSYM 수동 업로드

```bash
./whatap-dsym-upload.sh \
    --api-url  https://service.whatap.io \
    --pcode    1234 \
    --api-token YOUR_TOKEN \
    --app-version 2.1.0 \
    --dsym-path /path/to/MyApp.app.dSYM \
    --force --verbose
```

### 4.5 온프레미스 / 스테이징 서버 테스트

자체 호스팅된 WhatAp 서버(온프레미스) 또는 스테이징 환경으로 업로드하려면 `WHATAP_API_URL`을 해당 엔드포인트로 지정하세요. API 경로와 인증 방식은 SaaS와 동일합니다.

```bash
WHATAP_API_URL=https://whatap.example-corp.internal \
WHATAP_PCODE=1234 \
WHATAP_API_TOKEN=YOUR_TOKEN \
./tests/test_upload.sh
```

### 4.6 업로드 후 zip 삭제 (`deleteAfterUpload`)

스크립트는 압축 zip을 `$TMPDIR` 하위에 생성하며 종료 시 `trap`으로 **자동 삭제**합니다. 원본 `.dSYM` 디렉토리는 건드리지 않으므로 Xcode Organizer에서 그대로 보존됩니다. 별도 플래그 없이 기본 동작입니다.

---

## 5. API 토큰 발급 방법

1. WhatAp 대시보드(https://service.whatap.io) 로그인
2. 좌측 메뉴에서 대상 프로젝트(iOS) 선택
3. **프로젝트 설정** → **API 토큰** 메뉴
4. **토큰 생성** 버튼 클릭 → 권한에 **"dSYM 업로드"** 포함
5. 발급된 토큰을 복사하여 `WHATAP_API_TOKEN`으로 사용

> ⚠️ 토큰은 Secret입니다. 저장소/로그/Slack에 커밋·출력하지 마세요. CI에서는 반드시 Secret 저장소 사용.

**프로젝트 코드(pcode)**는 같은 페이지 상단 또는 URL(`/project/{pcode}/...`)에서 확인할 수 있습니다.

---

## 6. 동작 원리

```
┌─────────────────────────────────────────────────────────────┐
│  Xcode Archive                                              │
│     ↓                                                        │
│  Build Phase: Run Script                                    │
│     ↓                                                        │
│  whatap-dsym-upload.sh                                      │
│     │                                                        │
│     ├─ 1. CONFIGURATION=Release 확인 (아니면 skip)          │
│     ├─ 2. $DWARF_DSYM_FOLDER_PATH/$DWARF_DSYM_FILE_NAME     │
│     │     에서 .dSYM 디렉토리 탐지                           │
│     ├─ 3. dwarfdump --uuid 로 UUID 추출                     │
│     ├─ 4. $MARKETING_VERSION 또는 Info.plist에서 버전 추출  │
│     ├─ 5. zip -r {UUID}.dSYM.zip MyApp.app.dSYM             │
│     └─ 6. POST /open/api/pcode/{pcode}/dsym/upload          │
│             ?appVersion={version}                           │
│             Headers: x-whatap-token: {token}                │
│             Body:    multipart/form-data (file=@...zip)     │
│     ↓                                                        │
│  WhatAp 서버가 dSYM 저장 → 크래시 리포트 심볼화 시 참조      │
└─────────────────────────────────────────────────────────────┘
```

**중요 포인트**

- 업로드는 **Release 빌드 전용**(기본). Debug·Simulator 빌드는 자동 skip하여 개발 속도에 영향 없음.
- dSYM zip은 `mktemp`로 생성 후 스크립트 종료 시 `trap`으로 **자동 정리**.
- curl 네트워크 오류·서버 4xx/5xx가 발생해도 **빌드를 실패시키지 않음** (`exit 0`). Archive 자체는 성공하도록 하고 업로드 실패는 로그에만 남깁니다.
- dSYM의 **UUID가 파일명에 포함**되므로 서버에서 동일 빌드 중복 업로드/검증이 가능합니다.

---

## 7. 트러블슈팅

### HTTP 401 Unauthorized
```
[WhatAp dSYM] ✗ 업로드 실패 (HTTP 401)
{"msg":"Unauthorized",...}
```
- `x-whatap-token` 누락 또는 값 오타.
- 토큰이 만료되었거나 **"dSYM 업로드" 권한이 없음**.
- → 대시보드에서 토큰 재발급 (섹션 5 참조).

### HTTP 404 Not Found
```
{"msg":"ERROR","code":404}
```
- `pcode`가 잘못되었거나 해당 프로젝트에 dSYM 업로드 기능이 활성화되지 않음.
- API URL 경로 오타 (예: `/open/api/...` 누락).
- → `WHATAP_PCODE`, `WHATAP_API_URL` 값 재확인.

### HTTP 413 Payload Too Large
- dSYM zip이 서버 허용 크기를 초과. 일반적으로 앱이 매우 크거나 Swift 심볼이 포함된 경우 수백 MB에 달할 수 있음.
- → 불필요한 정적 라이브러리 제거, Bitcode/Swift 심볼 설정 재검토.

### `dSYM 경로를 찾을 수 없음`
- Xcode Build Phase 외부에서 실행했거나, Archive가 아닌 일반 Build 결과라 dSYM이 생성되지 않음.
- → `--dsym-path`로 명시 지정하거나 Archive 빌드에서 실행.

### `UUID 추출 실패`
- `dwarfdump`이 PATH에 없거나 dSYM 내부 DWARF 파일이 손상됨.
- → Xcode Command Line Tools 설치 확인: `xcode-select --install`. (경고일 뿐 업로드는 계속 진행)

### 네트워크 에러 / 타임아웃
```
[WhatAp dSYM] ✗ curl 실패: ...
```
- 사내 프록시/방화벽이 `service.whatap.io`를 차단.
- curl max-time 300초 초과 (zip이 매우 크고 업로드 속도 느림).
- → `--verbose`로 재실행하여 단계 확인, 사내망에서는 프록시 허용 요청.

### Bitcode 사용 시 dSYM UUID 불일치 (App Store Connect에서 재다운로드 필요)
Bitcode를 활성화한 채 App Store에 업로드하면 Apple이 서버에서 **바이너리를 재컴파일**합니다. 이 과정에서 dSYM의 UUID가 바뀌므로, 로컬 Archive의 dSYM으로는 스토어 빌드의 크래시를 심볼화할 수 없습니다.

**해결 절차:**
1. [App Store Connect](https://appstoreconnect.apple.com) → 앱 선택 → **TestFlight** 또는 **App Store** → 해당 빌드
2. **Build Metadata** → **Download dSYM** 클릭 → `appDsyms.zip` 다운로드
3. 압축 해제 후 각 `.dSYM`을 스크립트로 개별 업로드:
   ```bash
   unzip appDsyms.zip -d /tmp/appDsyms
   for d in /tmp/appDsyms/*.dSYM; do
     ./whatap-dsym-upload.sh \
       --api-url  https://service.whatap.io \
       --pcode    1234 \
       --api-token "$WHATAP_API_TOKEN" \
       --app-version 2.1.0 \
       --dsym-path "$d" \
       --force
   done
   ```
4. 또는 Xcode **Organizer** → Archive 우클릭 → **Download Debug Symbols** 후 동일하게 업로드.

> 💡 Xcode 14+ 및 iOS 프로젝트에서는 Bitcode가 **deprecated**입니다. 새 프로젝트는 Build Settings에서 `ENABLE_BITCODE = NO`로 두는 것이 권장되며, 이 경우 로컬 Archive dSYM 업로드만으로 충분합니다.

### Debug 빌드에서 업로드되지 않음
- 의도된 동작입니다. 테스트하려면 `--force` 플래그 사용.

### 로그가 안 보임
- Xcode → Report Navigator(⌘9) → 해당 Archive → Build Log → "Upload dSYM to WhatAp" 섹션 펼치기.

---

## 8. 라이센스

MIT License © WhatAp Labs, Inc.

```
Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in
all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
THE SOFTWARE.
```
