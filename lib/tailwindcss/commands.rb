require "etc"
require "shellwords"
require "tailwindcss/ruby"

module Tailwindcss
  module Commands
    class << self
      def compile_command(input: "app/assets/tailwind/application.css", output: "app/assets/builds/tailwind.css",
                          debug: false, silent: false, **kwargs)
        debug = ENV["TAILWINDCSS_DEBUG"].present? if ENV.key?("TAILWINDCSS_DEBUG")

        command = [
          Tailwindcss::Ruby.executable(**kwargs),
          "-i", rails_root.join(input).to_s,
          "-o", rails_root.join(output).to_s,
        ]

        command << "--minify" unless (debug || rails_css_compressor?)
        command << "--silent" if silent

        postcss_path = rails_root.join("postcss.config.js")
        command += ["--postcss", postcss_path.to_s] if File.exist?(postcss_path)

        command
      end

      # The extra builds of config.tailwindcss.builds, as { input => output } paths relative to Rails.root.
      def builds
        defined?(Rails) && Rails.application ? Rails.application.config.tailwindcss.builds : {}
      end

      # The compile commands of the default build and of each extra build.
      def compile_commands(**kwargs)
        [compile_command(**kwargs)] + builds_compile_commands(**kwargs)
      end

      def builds_compile_commands(**kwargs)
        builds.map { |input, output| compile_command(input: input, output: output, **kwargs) }
      end

      # Runs the commands, at most jobs of them at the same time, and raises when one of them fails. A failed command
      # runs once more, because the Tailwind CLI sometimes cannot load its native lightningcss module when many builds
      # start together.
      def run_all(env, commands)
        failed = commands
        2.times do
          failed = run_commands(env, failed)
          break if failed.empty?
        end
        return if failed.empty?

        raise "tailwindcss failed for #{failed.size} of #{commands.size} builds:\n" +
          failed.map { |command| Shellwords.join(command) }.join("\n")
      end

      # The number of builds that run at the same time: config.tailwindcss.jobs, or else the number of processors. Each
      # build is a Tailwind CLI process that can use 200 MB, so a small server runs out of memory when all builds start
      # together.
      def jobs
        configured = Rails.application.config.tailwindcss.jobs if defined?(Rails) && Rails.application
        [(configured || Etc.nprocessors).to_i, 1].max
      end

      # Runs the commands, at most jobs of them at the same time, and returns the commands that failed.
      def run_commands(env, commands)
        queue = Queue.new
        commands.each { |command| queue << command }
        queue.close
        failed = Queue.new

        Array.new([jobs, commands.size].min) do
          Thread.new do
            while (command = queue.pop)
              failed << command unless Process.wait2(Process.spawn(env, *command)).last.success?
            end
          end
        end.each(&:join)

        failed.close
        failed_commands = []
        while (command = failed.pop)
          failed_commands << command
        end
        commands.select { |command| failed_commands.include?(command) }
      end

      # The folders whose changes rebuild the extra builds in watch mode: config.tailwindcss.watch_paths, or the
      # folders of the build inputs and the usual Rails folders with class names. Do not include the outputs.
      def watch_paths
        paths = Rails.application.config.tailwindcss.watch_paths ||
          builds.keys.map { |input| File.dirname(input) } + %w[app/views app/helpers app/javascript app/components]
        paths.map { |path| rails_root.join(path) }.uniq.select(&:directory?).map(&:to_s)
      end

      # Builds the extra builds, then builds them again each time a file in watch_paths changes. The Tailwind CLI
      # watches one input for each process, so a thread polls the file watcher of the application instead.
      def watch_builds(env, **kwargs)
        commands = builds_compile_commands(**kwargs)
        checker = Rails.application.config.file_watcher.new([], watch_paths.index_with { [] }) do
          run_all(env, commands)
        rescue RuntimeError => error
          warn error.message
        end
        checker.execute

        Thread.new do
          loop do
            sleep 0.5
            checker.execute_if_updated
          end
        end
      end

      def watch_command(always: false, **kwargs)
        compile_command(**kwargs).tap do |command|
          command << "-w"
          command << "always" if always
        end
      end

      def command_env(verbose:)
        {}.tap do |env|
          env["DEBUG"] = "1" if verbose
        end
      end

      def rails_root
        defined?(Rails) ? Rails.root : Pathname.new(Dir.pwd)
      end

      def rails_css_compressor?
        defined?(Rails) && Rails&.application&.config&.assets&.css_compressor.present?
      end
    end
  end
end
