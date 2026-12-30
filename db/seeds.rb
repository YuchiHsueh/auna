# Demo data for development. Safe to run repeatedly.
#
#   http://padelclub.localhost:3000   owner@padelclub.test (superadmin) / password123
#                                     admin@padelclub.test, operator@padelclub.test / password123
#   http://studio.localhost:3000      owner@studio.test (superadmin) / password123
return unless Rails.env.development?

def seed_account(attrs, location_name:, unit_type:, unit_names:)
  account = Account.find_or_create_by!(subdomain: attrs[:subdomain]) { |a| a.assign_attributes(attrs) }

  ActsAsTenant.with_tenant(account) do
    owner = User.find_or_initialize_by(email_address: "owner@#{account.subdomain}.test")
    owner.assign_attributes(first_name: "Owner", last_name: account.name, phone: "+51999000000", dni: "00000000",
                            password: "password123", role: :superadmin, email_verified_at: Time.current)
    owner.save!

    { admin: "Admin", operator: "Operator" }.each do |role, first_name|
      team = User.find_or_initialize_by(email_address: "#{role}@#{account.subdomain}.test")
      team.assign_attributes(first_name: first_name, last_name: account.name, phone: "+51999000001", dni: "00000001",
                             password: "password123", role: role, email_verified_at: Time.current)
      team.save!
    end

    location = Location.find_or_create_by!(name: location_name)
    (0..6).each do |wday|
      OpeningHour.find_or_create_by!(location: location, weekday: wday, opens_at: "08:00") { |h| h.closes_at = "22:00" }
    end

    type = UnitType.find_or_create_by!(name: unit_type[:name]) do |t|
      t.default_capacity = unit_type[:capacity]
      t.slot_minutes = unit_type[:slot_minutes]
    end

    unit_names.each_with_index do |name, index|
      Unit.find_or_create_by!(location: location, name: name) { |u| u.unit_type = type; u.position = index + 1 }
    end

    [ account, location ]
  end
end

padel, padel_location = seed_account(
  { name: "Padel Club", subdomain: "padelclub", time_zone: "America/Mexico_City", locale: "es" },
  location_name: "Sede Central",
  unit_type: { name: "Cancha de pádel", capacity: 4, slot_minutes: 60 },
  unit_names: [ "Cancha 1", "Cancha 2", "Cancha 3" ]
)
seed_account(
  { name: "Taller de Cerámica", subdomain: "studio", time_zone: "America/Mexico_City", locale: "es" },
  location_name: "Taller",
  unit_type: { name: "Torno", capacity: 1, slot_minutes: 120 },
  unit_names: (1..6).map { |n| "Torno #{n}" }
)

# One published open-play event tomorrow evening on two courts (8 spots).
ActsAsTenant.with_tenant(padel) do
  zone = Time.find_zone!(padel.time_zone)
  starts_at = zone.now.tomorrow.change(hour: 19)

  unless Event.exists?(title: "Juego abierto")
    event = Event.create!(location: padel_location, title: "Juego abierto", kind: :open_play,
                          starts_at: starts_at, ends_at: starts_at + 2.hours)
    event.plan_units!(Unit.where(name: [ "Cancha 1", "Cancha 2" ]))
    event.publish!
  end
end

# Demo players: one confirmed, two waiting for a manager's approval.
ActsAsTenant.with_tenant(padel) do
  event = Event.find_by!(title: "Juego abierto")
  owner = User.find_by!(role: :superadmin)

  [ [ "Lucía", "Fernández", "lucia@example.com", "+51987654321", "45678901", :confirmed ],
    [ "Mateo", "Rojas", "mateo@example.com", "+51987654322", "45678902", :pending ],
    [ "Valeria", "Quispe", "valeria@example.com", "+51987654323", "45678903", :pending ] ].each do |first, last, email, phone, dni, state|
    player = User.find_or_initialize_by(email_address: email)
    player.assign_attributes(first_name: first, last_name: last, phone: phone, dni: dni, password: "password123", role: :customer,
                             email_verified_at: Time.current)
    player.save!(context: :registration)

    next if Registration.exists?(event: event, user: player)
    registration = Registration.create!(event: event, user: player, spots: 1)
    registration.approve!(by: owner) if state == :confirmed
  end
end

puts "Seeded #{Account.count} accounts, #{ActsAsTenant.without_tenant { Unit.count }} units."
