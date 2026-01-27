require 'test_helper'

class CustomerTest < ActiveSupport::TestCase
  test 'valid customer with proper IIN' do
    customer = Customer.new(iin: '123456789012')
    assert customer.valid?
  end

  test 'invalid without IIN' do
    customer = Customer.new
    assert_not customer.valid?
    assert_includes customer.errors[:iin], "не может быть пустым"
  end

  test 'IIN must be 12 digits' do
    customer = Customer.new(iin: '12345')
    assert_not customer.valid?

    customer.iin = '12345678901234'
    assert_not customer.valid?

    customer.iin = 'abcdefghijkl'
    assert_not customer.valid?

    customer.iin = '123456789012'
    assert customer.valid?
  end

  test 'IIN must be unique' do
    Customer.create!(iin: '123456789012')
    duplicate = Customer.new(iin: '123456789012')

    assert_not duplicate.valid?
  end

  test 'display_name shows name when present' do
    customer = Customer.create!(iin: '123456789012', name: 'Test User')
    assert_equal 'Test User', customer.display_name
  end

  test 'display_name shows masked IIN when name is blank' do
    customer = Customer.create!(iin: '123456789012')
    assert_equal 'Клиент 1234***', customer.display_name
  end
end
