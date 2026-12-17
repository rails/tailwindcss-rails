require "test_helper"
require "minitest/mock"

class Tailwindcss::CommandsTest < ActiveSupport::TestCase
  attr_accessor :executable

  def setup
    super
    @executable = Tailwindcss::Ruby.executable
  end

  test ".compile_command" do
    Rails.stub(:root, File) do # Rails.root won't work in this test suite
      actual = Tailwindcss::Commands.compile_command
      assert_kind_of(Array, actual)
      assert_equal(executable, actual.first)
      assert_includes(actual, "-i")
      assert_includes(actual, "-o")
    end
  end

  test ".compile_command debug flag" do
    Rails.stub(:root, File) do # Rails.root won't work in this test suite
      actual = Tailwindcss::Commands.compile_command
      assert_kind_of(Array, actual)
      assert_equal(executable, actual.first)
      assert_includes(actual, "--minify")

      actual = Tailwindcss::Commands.compile_command(debug: true)
      assert_kind_of(Array, actual)
      assert_equal(executable, actual.first)
      refute_includes(actual, "--minify")
    end
  end

  test ".compile_command debug environment variable" do
    begin
      Rails.stub(:root, File) do # Rails.root won't work in this test suite
        ENV["TAILWINDCSS_DEBUG"] = ""
        actual = Tailwindcss::Commands.compile_command
        assert_kind_of(Array, actual)
        assert_includes(actual, "--minify")

        actual = Tailwindcss::Commands.compile_command(debug: true)
        assert_kind_of(Array, actual)
        assert_includes(actual, "--minify")

        ENV["TAILWINDCSS_DEBUG"] = "any non-blank value"
        actual = Tailwindcss::Commands.compile_command
        assert_kind_of(Array, actual)
        refute_includes(actual, "--minify")

        actual = Tailwindcss::Commands.compile_command(debug: true)
        assert_kind_of(Array, actual)
        refute_includes(actual, "--minify")
      end
    ensure
      ENV.delete('TAILWINDCSS_DEBUG')
    end
  end

  test ".compile_command silent flag" do
    Rails.stub(:root, File) do # Rails.root won't work in this test suite
      actual = Tailwindcss::Commands.compile_command
      refute_includes(actual, "--silent")

      actual = Tailwindcss::Commands.compile_command(silent: true)
      assert_includes(actual, "--silent")
    end
  end

  test ".compile_command when Rails compression is on" do
    Rails.stub(:root, File) do # Rails.root won't work in this test suite
      Tailwindcss::Commands.stub(:rails_css_compressor?, true) do
        actual = Tailwindcss::Commands.compile_command
        assert_kind_of(Array, actual)
        refute_includes(actual, "--minify")
      end

      Tailwindcss::Commands.stub(:rails_css_compressor?, false) do
        actual = Tailwindcss::Commands.compile_command
        assert_kind_of(Array, actual)
        assert_includes(actual, "--minify")
      end
    end
  end

  test ".compile_command when postcss.config.js exists" do
    Dir.mktmpdir do |tmpdir|
      Rails.stub(:root, Pathname.new(tmpdir))  do # Rails.root won't work in this test suite
        actual = Tailwindcss::Commands.compile_command
        assert_kind_of(Array, actual)
        assert_equal(executable, actual.first)
        refute_includes(actual, "--postcss")

        config_file = Rails.root.join("postcss.config.js")
        FileUtils.touch(config_file)
        actual = Tailwindcss::Commands.compile_command
        assert_kind_of(Array, actual)
        assert_equal(executable, actual.first)
        assert_includes(actual, "--postcss")
        postcss_index = actual.index("--postcss")
        assert_equal(actual[postcss_index + 1], config_file.to_s)
      end
    end
  end

  test ".watch_command" do
    Rails.stub(:root, File) do # Rails.root won't work in this test suite
      actual = Tailwindcss::Commands.watch_command
      assert_kind_of(Array, actual)
      assert_equal(executable, actual.first)
      assert_includes(actual, "-w")
      refute_includes(actual, "-p")
      assert_includes(actual, "--minify")

      actual = Tailwindcss::Commands.watch_command(debug: true)
      assert_kind_of(Array, actual)
      assert_equal(executable, actual.first)
      assert_includes(actual, "-w")
      refute_includes(actual, "-p")
      refute_includes(actual, "--minify")

      actual = Tailwindcss::Commands.watch_command(always: true)
      assert_kind_of(Array, actual)
      assert_equal(executable, actual.first)
      assert_includes(actual, "-w")
      assert_includes(actual, "always")

      actual = Tailwindcss::Commands.watch_command(silent: true)
      assert_kind_of(Array, actual)
      assert_equal(executable, actual.first)
      assert_includes(actual, "-w")
      assert_includes(actual, "--silent")
    end
  end

  test ".compile_command with an input and an output" do
    Rails.stub(:root, Pathname.new("/app")) do # Rails.root won't work in this test suite
      actual = Tailwindcss::Commands.compile_command(input: "app/assets/tailwind/admin.css", output: "app/assets/builds/admin.css")
      assert_equal("/app/app/assets/tailwind/admin.css", actual[actual.index("-i") + 1])
      assert_equal("/app/app/assets/builds/admin.css", actual[actual.index("-o") + 1])
    end
  end

  test ".compile_commands" do
    Rails.stub(:root, Pathname.new("/app")) do # Rails.root won't work in this test suite
      Tailwindcss::Commands.stub(:builds, {}) do
        assert_equal([Tailwindcss::Commands.compile_command], Tailwindcss::Commands.compile_commands)
      end

      Tailwindcss::Commands.stub(:builds, { "app/assets/tailwind/admin.css" => "app/assets/builds/admin.css" }) do
        actual = Tailwindcss::Commands.compile_commands(debug: true)
        assert_equal(2, actual.size)
        assert_equal(Tailwindcss::Commands.compile_command(debug: true), actual.first)
        assert_equal("/app/app/assets/tailwind/admin.css", actual.last[actual.last.index("-i") + 1])
        refute_includes(actual.last, "--minify")
      end
    end
  end

  test ".run_all" do
    Dir.mktmpdir do |tmpdir|
      commands = %w[a b].map { |name| [RbConfig.ruby, "-e", "File.write(#{File.join(tmpdir, name).inspect}, '')"] }
      Tailwindcss::Commands.run_all({}, commands)
      assert(File.exist?(File.join(tmpdir, "a")))
      assert(File.exist?(File.join(tmpdir, "b")))
    end
  end

  test ".run_all when a command fails" do
    commands = [[RbConfig.ruby, "-e", "exit"], [RbConfig.ruby, "-e", "exit 1"]]
    error = assert_raises(RuntimeError) { Tailwindcss::Commands.run_all({}, commands) }
    assert_includes(error.message, "1 of 2 builds")
    assert_includes(error.message, "exit\\ 1")
  end

  test ".run_all runs a failed command once more" do
    Dir.mktmpdir do |tmpdir|
      marker = File.join(tmpdir, "failed_once").inspect
      flaky = [RbConfig.ruby, "-e", "File.exist?(#{marker}) ? exit : (File.write(#{marker}, '') && exit(1))"]
      Tailwindcss::Commands.run_all({}, [flaky])
      assert(File.exist?(File.join(tmpdir, "failed_once")))
    end
  end

  test ".jobs" do
    config = ActiveSupport::OrderedOptions.new
    application = Struct.new(:config).new(Struct.new(:tailwindcss).new(config))

    Rails.stub(:application, application) do
      config.jobs = 3
      assert_equal(3, Tailwindcss::Commands.jobs)

      config.jobs = 0
      assert_equal(1, Tailwindcss::Commands.jobs)

      config.jobs = nil
      assert_equal(Etc.nprocessors, Tailwindcss::Commands.jobs)
    end
  end

  test ".run_commands runs at most jobs commands at the same time" do
    Dir.mktmpdir do |tmpdir|
      # Each command fails when another one holds the lock folder.
      lock = File.join(tmpdir, "lock").inspect
      command = [RbConfig.ruby, "-e", "begin; Dir.mkdir(#{lock}); rescue Errno::EEXIST; exit 1; end; sleep 0.3; Dir.rmdir(#{lock})"]
      commands = Array.new(3) { command.dup }

      Tailwindcss::Commands.stub(:jobs, 1) do
        assert_empty(Tailwindcss::Commands.run_commands({}, commands))
      end
      Tailwindcss::Commands.stub(:jobs, 3) do
        refute_empty(Tailwindcss::Commands.run_commands({}, commands))
      end
    end
  end

  test ".watch_paths" do
    Dir.mktmpdir do |tmpdir|
      root = Pathname.new(tmpdir)
      %w[app/assets/tailwind app/views app/helpers app/frontend].each { |path| FileUtils.mkdir_p(root.join(path)) }
      config = ActiveSupport::OrderedOptions.new
      application = Struct.new(:config).new(Struct.new(:tailwindcss).new(config))

      Rails.stub(:root, root) do # Rails.root won't work in this test suite
        Rails.stub(:application, application) do
          Tailwindcss::Commands.stub(:builds, { "app/assets/tailwind/admin.css" => "app/assets/builds/admin.css" }) do
            assert_equal(
              %w[app/assets/tailwind app/views app/helpers].map { |path| root.join(path).to_s },
              Tailwindcss::Commands.watch_paths
            )

            config.watch_paths = %w[app/frontend app/missing]
            assert_equal([root.join("app/frontend").to_s], Tailwindcss::Commands.watch_paths)
          end
        end
      end
    end
  end

  test ".watch_builds builds and builds again on a change" do
    Dir.mktmpdir do |tmpdir|
      root = Pathname.new(tmpdir)
      FileUtils.mkdir_p(root.join("app/assets/tailwind"))
      input = root.join("app/assets/tailwind/admin.css")
      output = root.join("app/assets/builds/admin.css")
      File.write(input, ".a { color: red; }")
      config = ActiveSupport::OrderedOptions.new
      config.watch_paths = %w[app/assets/tailwind]
      application = Struct.new(:config).new(
        Struct.new(:tailwindcss, :file_watcher).new(config, ActiveSupport::FileUpdateChecker)
      )

      Rails.stub(:root, root) do # Rails.root won't work in this test suite
        Rails.stub(:application, application) do
          Tailwindcss::Commands.stub(:builds, { input.to_s => output.to_s }) do
            thread = Tailwindcss::Commands.watch_builds({}, debug: true)
            assert_includes(File.read(output), "color: red")

            sleep 1 # the file watcher compares modification times
            File.write(input, ".a { color: blue; }")
            assert(10.times.any? { sleep 0.5; File.read(output).include?("color: blue") })
          ensure
            thread&.kill
          end
        end
      end
    end
  end
end
