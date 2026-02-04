# Clear existing data in development
if Rails.env.development?
  puts 'Cleaning database...'
  TicketService.destroy_all
  Ticket.destroy_all
  Customer.destroy_all
  ManagerService.destroy_all
  Manager.destroy_all
  BranchService.destroy_all
  Service.destroy_all
  Branch.destroy_all
end

puts 'Creating branches...'

branches = [
  { name: 'Центральный офис', code: 'HQ001', address: 'ул. Абая 10, Алматы', is_premium: true },
  { name: 'Филиал Достык', code: 'ALM001', address: 'пр. Достык 50, Алматы', is_premium: false },
  { name: 'Филиал Сатпаева', code: 'ALM002', address: 'ул. Сатпаева 22, Алматы', is_premium: false },
  { name: 'Филиал Астана', code: 'AST001', address: 'пр. Республики 15, Астана', is_premium: true },
  { name: 'Филиал Шымкент', code: 'SHY001', address: 'ул. Тауке Хана 5, Шымкент', is_premium: false }
]

branches.each do |branch_attrs|
  Branch.find_or_create_by!(code: branch_attrs[:code]) do |branch|
    branch.assign_attributes(branch_attrs)
  end
end

puts 'Creating services...'

services = [
  # Физические лица
  { name: 'Открытие счета', code: 'ACC_OPEN', segment: 'individual', estimated_duration_minutes: 15 },
  { name: 'Выдача карты', code: 'CARD_ISSUE', segment: 'individual', estimated_duration_minutes: 10 },
  { name: 'Кредит наличными', code: 'CASH_LOAN', segment: 'individual', estimated_duration_minutes: 30 },
  { name: 'Ипотека', code: 'MORTGAGE', segment: 'individual', estimated_duration_minutes: 45 },
  { name: 'Депозиты', code: 'DEPOSIT', segment: 'individual', estimated_duration_minutes: 20 },
  { name: 'Переводы', code: 'TRANSFER', segment: 'individual', estimated_duration_minutes: 10 },
  { name: 'Валютные операции', code: 'FOREX', segment: 'individual', estimated_duration_minutes: 15 },

  # ИП
  { name: 'Открытие счета ИП', code: 'IP_ACC', segment: 'sole_proprietor', estimated_duration_minutes: 20 },
  { name: 'Кредит для бизнеса', code: 'BIZ_LOAN', segment: 'sole_proprietor', estimated_duration_minutes: 40 },

  # Юридические лица
  { name: 'РКО для ЮЛ', code: 'RKO', segment: 'legal_entity', estimated_duration_minutes: 30 },
  { name: 'Корпоративные карты', code: 'CORP_CARD', segment: 'legal_entity', estimated_duration_minutes: 25 },

  # Premier
  { name: 'Private Banking', code: 'PRIVATE', segment: 'premier', estimated_duration_minutes: 60 },
  { name: 'Инвестиции', code: 'INVEST', segment: 'premier', estimated_duration_minutes: 45 }
]

services.each do |service_attrs|
  Service.find_or_create_by!(code: service_attrs[:code]) do |service|
    service.assign_attributes(service_attrs)
  end
end

puts 'Linking services to branches...'

Branch.all.each do |branch|
  Service.all.each do |service|
    # Premier branches get all services, regular branches get non-premier services
    next if service.segment == 'premier' && !branch.is_premium

    BranchService.find_or_create_by!(branch: branch, service: service)
  end
end

puts 'Creating managers...'

managers_data = [
  { branch_code: 'HQ001', name: 'Алия Нурланова', email: 'aliya@bank.kz', role: 'mp' },
  { branch_code: 'HQ001', name: 'Бауыржан Сериков', email: 'baurzhan@bank.kz', role: 'mkp' },
  { branch_code: 'ALM001', name: 'Гульнара Касымова', email: 'gulnara@bank.kz', role: 'mp' },
  { branch_code: 'ALM001', name: 'Данияр Муратов', email: 'daniyar@bank.kz', role: 'mk' },
  { branch_code: 'ALM002', name: 'Елена Петрова', email: 'elena@bank.kz', role: 'mp' },
  { branch_code: 'AST001', name: 'Жанар Оспанова', email: 'zhanar@bank.kz', role: 'mkp' },
  { branch_code: 'SHY001', name: 'Ильяс Ахметов', email: 'ilyas@bank.kz', role: 'mp' }
]

managers_data.each do |manager_attrs|
  branch = Branch.find_by!(code: manager_attrs[:branch_code])
  Manager.find_or_create_by!(email: manager_attrs[:email]) do |manager|
    manager.name = manager_attrs[:name]
    manager.role = manager_attrs[:role]
    manager.branch = branch
  end
end

puts 'Linking services to managers...'

Manager.all.each do |manager|
  manager.branch.services.each do |service|
    ManagerService.find_or_create_by!(manager: manager, service: service)
  end
end

puts 'Creating sample customers and tickets for testing...'

if Rails.env.development?
  # Create some sample customers
  # Using valid IINs with correct check digits
  # Format: YYMMDDCXXXXC where:
  # - YYMMDD: birth date (87-05-15 = May 15, 1987)
  # - C: century/gender (3=1900s male, 4=1900s female, 5=2000s male, 6=2000s female)
  # - XXXX: sequence
  # - C: check digit (calculated using Kazakhstan IIN algorithm)
  customers = [
    { iin: '870515300129', name: 'Асан Кайсарович', phone: '+77012345678', segment: 'individual' },  # 1987-05-15, male (age 38)
    { iin: '900820400459', name: 'Бибигуль Серикова', phone: '+77019876543', segment: 'individual' },  # 1990-08-20, female (age 35)
    { iin: '850310300785', name: 'Владимир Иванов', phone: '+77011112233', segment: 'individual' },   # 1985-03-10, male (age 40)
    { iin: '920623350104', name: 'Мирас Бикмагамбетов', phone: '+77073332530', segment: 'individual' },  # 1992-06-23, male
    { iin: '781203401071', name: 'Оксана Пугач', phone: '+77012355631', segment: 'individual' }  # 1978-12-03, female
  ]

  customers.each do |customer_attrs|
    begin
      Customer.find_or_create_by!(iin: customer_attrs[:iin]) do |customer|
        customer.assign_attributes(customer_attrs)
      end
    rescue ActiveRecord::RecordInvalid => e
      puts "Error creating customer #{customer_attrs[:iin]}: #{e.record.errors.full_messages.join(', ')}"
      raise
    end
  end

  # Create sample tickets in the first branch
  branch = Branch.find_by!(code: 'ALM001')
  service = branch.services.first

  Customer.all.each_with_index do |customer, index|
    ticket = Ticket.create!(
      branch: branch,
      customer: customer,
      is_priority: index == 1  # Second customer is priority
    )

    TicketService.create!(
      ticket: ticket,
      service: service,
      position: 1
    )
  end
end

puts 'Seed completed!'
puts "Created #{Branch.count} branches"
puts "Created #{Service.count} services"
puts "Created #{Manager.count} managers"
puts "Created #{Customer.count} customers"
puts "Created #{Ticket.count} tickets"
