class ManagerQueueChannel < ApplicationCable::Channel
  def subscribed
    if params[:branch_id]
      stream_from "manager_queue_#{params[:branch_id]}"
    end
  end

  def unsubscribed
    # Any cleanup needed when channel is unsubscribed
  end
end
