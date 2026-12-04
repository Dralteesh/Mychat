import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/validators/input_validators.dart';

void main() {
  group('normalizePhone', () {
    test('يقبل E.164 ويزيل الفواصل', () {
      expect(InputValidators.normalizePhone('+966 50 123 4567'), '+966501234567');
      expect(InputValidators.normalizePhone('+1 (415) 555-0132'), '+14155550132');
    });
    test('00 تتحوّل إلى +', () {
      expect(InputValidators.normalizePhone('00966501234567'), '+966501234567');
    });
    test('الأرقام العربية والفارسية', () {
      expect(InputValidators.normalizePhone('+٩٦٦٥٠١٢٣٤٥٦٧'), '+966501234567');
      expect(InputValidators.normalizePhone('+۹۸۹۱۲۳۴۵۶۷۸۹'), '+989123456789');
    });
    test('يرفض بلا رمز دولي أو بطول خاطئ أو بحروف', () {
      expect(InputValidators.normalizePhone('0501234567'), isNull);
      expect(InputValidators.normalizePhone('+12345'), isNull);
      expect(InputValidators.normalizePhone('+1234567890123456'), isNull);
      expect(InputValidators.normalizePhone('+0966501234567'), isNull);
      expect(InputValidators.normalizePhone('+9665abc4567'), isNull);
      expect(InputValidators.normalizePhone(''), isNull);
    });
  });

  group('normalizeOtp', () {
    test('6 أرقام فقط', () {
      expect(InputValidators.normalizeOtp('123456'), '123456');
      expect(InputValidators.normalizeOtp('١٢٣ ٤٥٦'), '123456');
      expect(InputValidators.normalizeOtp('12345'), isNull);
      expect(InputValidators.normalizeOtp('1234567'), isNull);
      expect(InputValidators.normalizeOtp('12a456'), isNull);
    });
  });

  group('الاسم والنبذة', () {
    test('الاسم: طي المسافات وحدّ الطول', () {
      expect(InputValidators.normalizeDisplayName('  أحمد   علي '), 'أحمد علي');
      expect(InputValidators.normalizeDisplayName('أ'), isNull);
      expect(InputValidators.normalizeDisplayName('   '), isNull);
      expect(InputValidators.normalizeDisplayName('ا' * 41), isNull);
      expect(InputValidators.normalizeDisplayName('ا' * 40), 'ا' * 40);
    });
    test('النبذة تُقتطع عند 140', () {
      expect(InputValidators.normalizeAbout('  hi  '), 'hi');
      expect(InputValidators.normalizeAbout('x' * 200).length, 140);
    });
  });
}
