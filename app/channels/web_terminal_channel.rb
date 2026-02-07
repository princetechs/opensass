# WebTerminalChannel provides interactive shell access to containers
# Uses Docker exec with polling for output
class WebTerminalChannel < ApplicationCable::Channel
  def subscribed
    @project = Project.find_by(id: params[:project_id])

    unless @project && current_user.can_access_project?(@project)
      transmit({ error: "Access denied" })
      reject
      return
    end

    @container = @project.container
    unless @container&.running?
      transmit({ error: "Container is not running" })
      reject
      return
    end

    @session_id = "terminal_#{@project.id}_#{current_user.id}_#{Time.current.to_i}"
    stream_from "web_terminal_#{@session_id}"

    transmit({ status: "connected", message: "Terminal ready. Type commands below." })

    # Send initial prompt
    transmit({ output: "\r\n# OpenClaw Container Terminal\r\n# Type 'help' for available commands\r\n\r\n$ " })
  end

  def receive(data)
    return unless @container&.running?

    input = data["input"]
    return if input.blank?

    begin
      docker_container = Docker::Container.get(@container.docker_id)

      # Execute the command and get output
      if input.strip == "\r" || input.strip == "\n"
        # Just pressed enter with no command
        transmit({ output: "\r\n$ " })
      else
        # Clean the input (remove carriage returns)
        clean_input = input.gsub(/[\r\n]+$/, "")

        if clean_input.present?
          # Execute command in container as 'node' user (UID 1000)
          stdout, stderr, _exit_code = docker_container.exec(
            [ "sh", "-c", clean_input ],
            user: "node"
          )

          output = stdout.join
          error_output = stderr.join

          response = "\r\n"
          response += output if output.present?
          response += error_output if error_output.present?
          response += "\r\n$ "

          transmit({ output: response })
        else
          transmit({ output: "\r\n$ " })
        end
      end
    rescue Docker::Error::NotFoundError
      transmit({ error: "Container not found" })
    rescue Docker::Error::ServerError => e
      transmit({ error: "Command failed: #{e.message}" })
    rescue => e
      Rails.logger.error("WebTerminal error: #{e.message}")
      transmit({ error: "An error occurred" })
    end
  end

  def unsubscribed
    Containers::TerminalService.stop_session(@session_id) if @session_id
  end
end
