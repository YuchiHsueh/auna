# Store every datetime as timestamptz. Required by the allocations exclusion constraint
# (tstzrange is only IMMUTABLE on timestamptz) and avoids ambiguity about time zones.
ActiveSupport.on_load(:active_record_postgresqladapter) do
  self.datetime_type = :timestamptz
end
