// 캡처 속 글자(OCR 결과)를 보고 카테고리를 정하는 간단한 규칙.
// 나중에 사용자가 고친 결과를 학습에 쓰거나 AI 모델로 바꿀 수 있어요.

class Classifier {
  static const categories = ['대화 캡처', '영수증·서류', '쇼핑', '지도·주차', '정보·글', '밈·짤', '기타'];
  static const fallback = '기타';

  static const _keywords = {
    '대화 캡처': ['읽음', '메시지', '답장', '카카오톡', '전송', '채팅', '입력'],
    '영수증·서류': ['합계', '결제', '승인', '영수증', '부가세', '카드번호', '사업자', '금액', '계좌', '이체', '증명서', '신청서', '예금주'],
    '쇼핑': ['장바구니', '구매하기', '바로구매', '배송', '할인', '쿠폰', '무료배송', '옵션', '최저가', '리뷰', '품절'],
    '지도·주차': ['주차', '길찾기', '출발', '도착', 'km', '도보', '지하철', '버스', '정류장', '출구'],
  };

  static String classify(String text) {
    final t = text.replaceAll(RegExp(r'\s'), '');
    if (t.length < 12) return '밈·짤'; // 글자가 거의 없는 이미지

    final scores = <String, int>{};
    _keywords.forEach((cat, kws) => scores[cat] = kws.where(t.contains).length);
    // 카톡 등 메신저의 "오후 3:12" 같은 시간 표시
    final chatTimes = RegExp(r'(오전|오후)\s?\d{1,2}:\d{2}').allMatches(text).length;
    scores['대화 캡처'] = scores['대화 캡처']! + chatTimes * 2;

    final best = scores.entries.reduce((a, b) => a.value >= b.value ? a : b);
    if (best.value >= 2) return best.key;
    if (t.length < 60) return '밈·짤';
    return '정보·글';
  }
}
