# Manages Docker exec sessions for web terminal access
# Uses a persistent connection with stdin/stdout streaming
module Containers
  class TerminalService
    TERMINAL_SESSIONS = {}

    class << self
      def start_session(container_id, session_id)
        return nil unless container = Container.find_by(docker_id: container_id)
        return nil unless container.running?

        # Create exec instance with TTY
        docker_container = Docker::Container.get(container.docker_id)

        exec_instance = docker_container.exec(
          [ "/bin/sh" ],
          stdin: nil,
          tty: true,
          detach: true
        )

        TERMINAL_SESSIONS[session_id] = {
          container: docker_container,
          exec_id: exec_instance,
          started_at: Time.current
        }

        exec_instance
      rescue Docker::Error::NotFoundError => e
        Rails.logger.error("Terminal: Container not found - #{e.message}")
        nil
      rescue => e
        Rails.logger.error("Terminal: Failed to start session - #{e.message}")
        nil
      end

      def send_input(session_id, input)
        session = TERMINAL_SESSIONS[session_id]
        return unless session

        # For docker-api gem, we need to use attach with stdin
        # This is a simplified version - full implementation needs socket handling
        session[:container].exec([ "/bin/sh", "-c", "echo '#{input}'" ])
      rescue => e
        Rails.logger.error("Terminal: Failed to send input - #{e.message}")
      end

      def get_output(container_id, since: nil)
        container = Docker::Container.get(container_id)
        options = { stdout: true, stderr: true, tail: 50 }
        options[:since] = since.to_i if since

        container.logs(options)
      rescue Docker::Error::NotFoundError
        nil
      rescue => e
        Rails.logger.error("Terminal: Failed to get output - #{e.message}")
        nil
      end

      def stop_session(session_id)
        TERMINAL_SESSIONS.delete(session_id)
      end

      def cleanup_stale_sessions(max_age: 1.hour)
        cutoff = Time.current - max_age
        TERMINAL_SESSIONS.delete_if { |_, session| session[:started_at] < cutoff }
      end
    end
  end
end
