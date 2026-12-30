module ApplicationHelper
  INPUT_CLASSES = "block w-full rounded-lg border border-slate-300 bg-white px-3 py-2.5 text-base shadow-sm focus:border-emerald-600 focus:outline-2 focus:outline-emerald-600".freeze
  BUTTON_CLASSES = "inline-flex w-full sm:w-auto items-center justify-center rounded-lg bg-emerald-700 px-4 py-2.5 font-medium text-white hover:bg-emerald-600 cursor-pointer".freeze

  def input_classes = INPUT_CLASSES
  def button_classes = BUTTON_CLASSES

  def page_title
    [ content_for(:title).presence, current_account&.name, "Auna" ].compact.uniq.join(" · ")
  end

  def locale_switch_links
    I18n.available_locales.map do |locale|
      link_to locale.to_s.upcase, locale_path(locale),
              class: [ "px-1.5 py-0.5 rounded", (locale == I18n.locale ? "bg-emerald-100 text-emerald-900 font-semibold" : "text-slate-600 hover:text-slate-900") ],
              "aria-current": (locale == I18n.locale ? "true" : nil)
    end.then { |links| safe_join(links, " ") }
  end

  # "mié 13 ene · 19:00–21:00" in the business's time zone (explicit, because mailers and jobs
  # do not run inside the request's Time.zone).
  def event_when(event, zone = Current.account&.time_zone || "UTC")
    starts = event.starts_at.in_time_zone(zone)
    ends = event.ends_at.in_time_zone(zone)
    "#{l(starts, format: "%a %-d %b")} · #{l(starts, format: "%H:%M")}–#{l(ends, format: "%H:%M")}"
  end

  # Colored label for a registration's state. A pending request is "waitlisted" while the
  # event is full for it.
  def registration_badge(registration)
    state = registration.waitlisted? ? :waitlisted : registration.status.to_sym
    tone = { pending: "bg-amber-100 text-amber-900", waitlisted: "bg-orange-100 text-orange-900",
             confirmed: "bg-emerald-100 text-emerald-900", rejected: "bg-red-100 text-red-800",
             cancelled: "bg-slate-200 text-slate-700" }.fetch(state)
    tag.span t("registrations.statuses.#{state}"), class: "inline-block rounded-full px-2.5 py-0.5 text-xs font-medium #{tone}"
  end

  # Requests waiting for a manager, for events that have not finished. Shown in the admin nav.
  def pending_approvals_count
    @pending_approvals_count ||= Registration.pending.for_upcoming_events.count
  end

  # Colors for what occupies a unit on the schedule: by kind, drafts dashed.
  def schedule_block_tone(block)
    return "border-2 border-dashed border-amber-500 bg-amber-50 text-amber-900" if block.draft?

    case block.allocation.kind
    when "rental" then "border-indigo-300 bg-indigo-100 text-indigo-900"
    when "maintenance" then "border-slate-400 bg-slate-300 text-slate-800"
    else
      { "tournament" => "border-violet-300 bg-violet-100 text-violet-900",
        "special_class" => "border-sky-300 bg-sky-100 text-sky-900" }.fetch(block.event.kind, "border-emerald-300 bg-emerald-100 text-emerald-900")
    end
  end

  def schedule_legend
    [ [ "border-emerald-300 bg-emerald-100", :open_play ], [ "border-sky-300 bg-sky-100", :special_class ],
      [ "border-violet-300 bg-violet-100", :tournament ], [ "border-indigo-300 bg-indigo-100", :rental ],
      [ "border-slate-400 bg-slate-300", :maintenance ], [ "border-2 border-dashed border-amber-500 bg-amber-50", :draft ],
      [ "border-slate-300 bg-slate-200", :closed ] ]
  end
end
