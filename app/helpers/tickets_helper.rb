module TicketsHelper
  def ticket_status_bg_class(ticket)
    case ticket.status
    when 'waiting'
      'bg-blue-500 text-white'
    when 'called'
      'bg-amber-500 text-white'
    when 'serving'
      'bg-emerald-500 text-white'
    when 'completed'
      'bg-gray-500 text-white'
    when 'cancelled'
      'bg-red-500 text-white'
    else
      'bg-gray-500 text-white'
    end
  end

  def ticket_status_badge_class(ticket)
    case ticket.status
    when 'waiting'
      'bg-blue-100 text-blue-800'
    when 'called'
      'bg-amber-100 text-amber-800'
    when 'serving'
      'bg-emerald-100 text-emerald-800'
    when 'completed'
      'bg-gray-100 text-gray-800'
    when 'cancelled'
      'bg-red-100 text-red-800'
    else
      'bg-gray-100 text-gray-800'
    end
  end
end
