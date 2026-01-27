# frozen_string_literal: true

# IIN (Individual Identification Number) Validator for Kazakhstan
# IIN Format: 12 digits - YYMMDDXNNNNC
# - YY: Year (00-99)
# - MM: Month (01-12)
# - DD: Day (01-31)
# - X: Gender & Century (3=male 1900s, 4=female 1900s, 5=male 2000s, 6=female 2000s)
# - NNNN: Serial number (0001-9999)
# - C: Check digit (calculated)
class IinValidator < ActiveModel::EachValidator
  INVALID_PATTERNS = %w[000000000000 111111111111 222222222222 333333333333
                        444444444444 555555555555 666666666666 777777777777
                        888888888888 999999999999].freeze

  CENTURY_GENDER_MAP = {
    '3' => { century: 1900, gender: 'male' },
    '4' => { century: 1900, gender: 'female' },
    '5' => { century: 2000, gender: 'male' },
    '6' => { century: 2000, gender: 'female' }
  }.freeze

  def validate_each(record, attribute, value)
    return if value.blank?

    # 1) Basic Format Checks
    validate_basic_format(record, attribute, value)
    return if record.errors[attribute].any?

    # 2) Date of Birth Validation (Digits 1-6)
    birth_date = validate_birth_date(record, attribute, value)
    return if record.errors[attribute].any?

    # 3) Validation of 7th Digit (Gender & Century)
    validate_gender_century(record, attribute, value, birth_date)
    return if record.errors[attribute].any?

    # 4) Digits 8-11 (Serial Number) - already covered by format check

    # 5) Optional: Check digit validation (digit 12)
    validate_check_digit(record, attribute, value) if options[:check_digit]
  end

  private

  def validate_basic_format(record, attribute, value)
    # Digits only
    unless value.match?(/\A\d+\z/)
      record.errors.add(attribute, :invalid_format, message: 'должен содержать только цифры')
      return
    end

    # Exactly 12 digits
    unless value.length == 12
      record.errors.add(attribute, :invalid_length, message: 'должен состоять из 12 цифр')
      return
    end

    # Reject obviously invalid patterns
    if INVALID_PATTERNS.include?(value)
      record.errors.add(attribute, :invalid_pattern, message: 'содержит недопустимую последовательность')
    end
  end

  def validate_birth_date(record, attribute, value)
    yy = value[0..1].to_i
    mm = value[2..3].to_i
    dd = value[4..5].to_i
    century_digit = value[6]

    # MM validation (01-12)
    unless (1..12).cover?(mm)
      record.errors.add(attribute, :invalid_month, message: 'содержит недопустимый месяц')
      return nil
    end

    # DD validation (01-31)
    unless (1..31).cover?(dd)
      record.errors.add(attribute, :invalid_day, message: 'содержит недопустимый день')
      return nil
    end

    # Determine century from 7th digit
    century_info = CENTURY_GENDER_MAP[century_digit]
    unless century_info
      record.errors.add(attribute, :invalid_century_digit,
                       message: '7-я цифра должна быть 3, 4, 5 или 6')
      return nil
    end

    year = century_info[:century] + yy

    # Calendar validation
    begin
      birth_date = Date.new(year, mm, dd)
    rescue Date::Error
      record.errors.add(attribute, :invalid_date,
                       message: 'содержит несуществующую дату')
      return nil
    end

    # Date must not be in the future
    if birth_date > Date.today
      record.errors.add(attribute, :future_date,
                       message: 'дата рождения не может быть в будущем')
      return nil
    end

    # Optional: minimum age requirement (default 16 years)
    min_age = options[:minimum_age] || 16
    if birth_date > min_age.years.ago
      record.errors.add(attribute, :too_young,
                       message: "возраст должен быть не менее #{min_age} лет")
      return nil
    end

    birth_date
  end

  def validate_gender_century(record, attribute, value, birth_date)
    return unless birth_date

    century_digit = value[6]
    century_info = CENTURY_GENDER_MAP[century_digit]

    # Verify century matches birth date
    expected_century = (birth_date.year / 100) * 100
    actual_century = century_info[:century]

    if expected_century != actual_century
      record.errors.add(attribute, :century_mismatch,
                       message: '7-я цифра не соответствует веку рождения')
    end

    # Store parsed gender if needed
    record.gender = century_info[:gender] if record.respond_to?(:gender=)
  end

  def validate_check_digit(record, attribute, value)
    # Check digit calculation for Kazakhstan IIN
    # Weights for positions 1-11
    weights1 = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]
    weights2 = [3, 4, 5, 6, 7, 8, 9, 10, 11, 1, 2]

    digits = value[0..10].chars.map(&:to_i)
    check_digit = value[11].to_i

    # First calculation
    sum1 = digits.zip(weights1).map { |d, w| d * w }.sum
    remainder1 = sum1 % 11

    if remainder1 == 10
      # Second calculation needed
      sum2 = digits.zip(weights2).map { |d, w| d * w }.sum
      remainder2 = sum2 % 11

      calculated_check = remainder2 == 10 ? 0 : remainder2
    else
      calculated_check = remainder1
    end

    if calculated_check != check_digit
      record.errors.add(attribute, :invalid_check_digit,
                       message: 'контрольная цифра неверна')
    end
  end
end
