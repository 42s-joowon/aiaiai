# 사진 아카이빙 앱 (프로토타입)

연도 → 지역 → 내 레이블로 사진을 찾고, 캡처는 글자를 읽어 자동 분류하는 갤러리 앱이에요. Flutter로 만들어서 안드로이드와 아이폰에서 모두 돌아가요.

## 들어 있는 기능

- **연도별 → 지역별 폴더**: 사진의 촬영 날짜와 GPS로 자동 정리 (예: 2025 → 대전 유성구)
- **내 레이블**: 여러 장 골라 "성심당 본점" 같은 레이블 붙이기. 근처 100m 사진에도 자동 적용
- **위치 없음 탭**: 날짜별로 묶고, 여러 장 골라 위치 일괄 지정. 같은 날 찍은 사진의 지역을 추천
- **캡처 자동 분류**: 한글 글자 인식으로 대화 캡처, 영수증·서류, 쇼핑, 지도·주차, 정보·글, 밈·짤로 분류. 틀리면 길게 눌러 변경
- **자주 찾는 사진**: 두 번 이상 연 사진을 홈 맨 위에 자동으로 모음
- **메모**와 **검색**: 레이블, 메모, 지역, 연도, 캡처 속 글자로 검색 (예: "2024 제주")
- **영상**도 사진과 똑같이 분류·레이블 가능 (재생은 아직 안 돼요)
- **삭제**: 휴지통(아이폰은 '최근 삭제된 항목')으로 보내서 30일 안에 복구 가능

레이블·메모·지정한 위치는 앱 안의 데이터베이스에 저장되고, **원본 사진 파일은 건드리지 않아요.** 그래서 앱을 지우면 레이블과 메모도 같이 사라져요.

## 설치해서 실행하기

### 1. 준비물

- Flutter SDK: https://docs.flutter.dev/get-started/install 에서 운영체제에 맞게 설치
- 안드로이드: Android Studio 설치, 폰에서 **개발자 옵션 → USB 디버깅** 켜고 USB로 연결
- 아이폰: Mac과 Xcode, 그리고 Apple 계정이 필요해요

설치 후 터미널에서 `flutter doctor`를 실행해 빨간 항목이 없는지 확인하세요.

### 2. 프로젝트 만들고 코드 넣기

```bash
flutter create photo_archive --org com.myname
cd photo_archive
flutter pub add photo_manager sqflite path geocoding google_mlkit_text_recognition
```

그다음 이 폴더의 `lib` 폴더로 새 프로젝트의 `lib` 폴더를 통째로 바꿔주세요.

### 3. 안드로이드 설정

`android/app/src/main/AndroidManifest.xml`에서 `<application` 줄 **위**에 추가:

```xml
<uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" android:maxSdkVersion="32" />
<uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="29" />
<uses-permission android:name="android.permission.READ_MEDIA_IMAGES" />
<uses-permission android:name="android.permission.READ_MEDIA_VIDEO" />
<uses-permission android:name="android.permission.ACCESS_MEDIA_LOCATION" />
<uses-permission android:name="android.permission.INTERNET" />
```

한글 글자 인식 모델을 쓰려면 `android/app/build.gradle.kts`(또는 `build.gradle`)의 `dependencies` 안에 추가:

```kotlin
implementation("com.google.mlkit:text-recognition-korean:16.0.1")
```

`dependencies` 블록이 없으면 파일 맨 아래에 새로 만들어 주세요.

### 4. 아이폰 설정 (아이폰에서 돌릴 때만)

`ios/Runner/Info.plist`의 `<dict>` 안에 추가:

```xml
<key>NSPhotoLibraryUsageDescription</key>
<string>사진을 연도와 지역별로 정리하기 위해 사진 보관함에 접근해요.</string>
```

`ios/Podfile`에서 맨 위 `platform :ios` 줄을 `platform :ios, '15.5'`로 바꾸고, `target 'Runner' do` 아래에 추가:

```ruby
pod 'GoogleMLKit/TextRecognitionKorean'
```

### 5. 실행

```bash
flutter run
```

처음 켜면 사진 권한을 묻고, 위쪽 진행 표시줄과 함께 정리를 시작해요. 사진이 많으면 첫 정리에 시간이 걸리고, 다음부터는 새 사진만 처리해요.

## 알아둘 점

- 이 코드는 실제 기기에서 빌드해 본 상태가 아니에요. 첫 빌드에서 오류가 나면 오류 메시지를 그대로 보내 주세요. 패키지 버전에 따라 이름이 조금 바뀐 함수가 있을 수 있어요.
- 지역 이름은 휴대폰에 내장된 지오코더로 찾아서 인터넷 연결이 필요해요. 아이폰은 요청 속도 제한 때문에 천천히 진행돼요.
- 캡처 분류는 키워드 규칙이라 정확도가 완벽하지 않아요. 고친 분류는 그대로 유지돼요.

## 다음 단계 아이디어

- 지도에서 위치를 찍어 지정하기, 카카오맵·네이버 지도 장소 데이터로 가게 이름 추천
- 위치를 원본 사진 파일에도 기록하는 옵션
- 레이블·메모 백업과 내보내기
- 동영상 재생, 잠금 폴더, 비슷한 사진 정리, 여행 자동 묶기
