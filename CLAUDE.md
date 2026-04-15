# WhatAp dSYM Upload Script for iOS

## 목표
Xcode Archive 빌드 후 dSYM 파일을 WhatAp 서버에 자동 업로드하는 셸 스크립트 + Swift Package Plugin 개발.

## API
- `POST /open/api/pcode/{pcode}/dsym/upload`
- 파라미터: `pcode` (path), `appVersion` (query), `file` (multipart .zip)
- 인증: `x-whatap-token` 헤더

## 요구사항

### 셸 스크립트 (whatap-dsym-upload.sh)
- Xcode Build Phase "Run Script"에 추가 가능
- Release 빌드 시에만 실행 ($CONFIGURATION = "Release")
- dSYM 경로 자동 감지: $DWARF_DSYM_FOLDER_PATH/$DWARF_DSYM_FILE_NAME
- dSYM 디렉토리를 zip 압축 후 업로드
- dwarfdump --uuid로 UUID 추출 → 파일명에 포함 ({UUID}.dSYM.zip)
- MARKETING_VERSION에서 앱 버전 자동 추출
- 옵션: --api-url, --pcode, --api-token, --app-version, --dsym-path
- 환경변수 지원: WHATAP_API_URL, WHATAP_PCODE, WHATAP_API_TOKEN
- 실패 시 빌드를 실패시키지 않음 (exit 0)
- 로그 출력 (성공/실패/skip 사유)

### fastlane 액션 (선택)
- `whatap_upload_dsym` 액션
- fastlane lane에서 호출 가능

### 테스트 방법
- 테스트 서버 URL / pcode / 토큰은 환경변수(`WHATAP_API_URL`, `WHATAP_PCODE`, `WHATAP_API_TOKEN`)로 전달
- 테스트용 dSYM 생성 후 업로드 검증
- 실제 Xcode 프로젝트에서 Build Phase 연동 테스트

## 프로젝트 구조
```
ios-xcode/
├── whatap-dsym-upload.sh        # 메인 스크립트
├── install.sh                   # 설치 스크립트
├── fastlane/
│   └── actions/
│       └── whatap_upload_dsym.rb
├── tests/
│   └── test_upload.sh
└── README.md
```
