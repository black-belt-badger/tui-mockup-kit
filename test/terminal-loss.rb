# Linux PTYs, Ruby stdlib and stty. Keep the supervisor outside the child's
# session so the kernel hangup cannot kill the observer or erase its status.
require 'pty'
require 'io/console'
require 'io/nonblock'
require 'timeout'
require 'tempfile'

def read_frame(io, marker)
  bytes = ''.b
  Timeout.timeout(8) { bytes << io.readpartial(4096) until bytes.include?(marker) }
  bytes
end

def attributes(slave)
  result = IO.popen(['stty', '-g'], in: slave, &:read)
  raise 'stty failed' unless $?.success?
  result
end

def check_modes(bytes, enabled)
  modes = enabled ? %w[1049h 25l 2004h] : %w[1049l 25h 2004l]
  modes.each { |mode| raise "missing DEC mode #{mode}" unless bytes.include?("\e[?#{mode}") }
end

# Each worker owns the final reference to a different master. EOF on the
# shared gate releases both workers; the kernel chooses the close order.
def close_concurrently(input, display)
  workers = []
  IO.pipe do |gate, release|
    IO.pipe do |ready, announce|
      [input, display].each do |master|
        workers << fork do
          release.close
          ready.close
          (master == input ? display : input).close
          announce.write('r')
          announce.close
          gate.read
          master.close
          exit! 0
        end
      end
      announce.close
      gate.close
      Timeout.timeout(8) do
        raise 'closers failed to arm' unless ready.read(2) == 'rr'
        input.close
        display.close
        release.close
        until workers.empty?
          _, status = Process.wait2(workers.first)
          workers.shift
          raise "PTY closer failed: #{status.inspect}" unless status.success?
        end
      end
    end
  end
ensure
  workers.each do |worker|
    begin
      Process.kill('KILL', worker)
    rescue Errno::ESRCH
      # Already exited; collect its status below.
    end
    Process.wait(worker)
  end
end

def check_case(mode, brick, command, controller: nil)
  both = %i[input_first output_first concurrent].include?(mode)
  input, slave = PTY.open
  reset_write = mode == :lose_output_during_reset
  reset_input = mode == :lose_input_during_restore
  read_error = %i[early_input_eio live_input_eio].include?(mode)
  write_probe = %i[output_redraw live_output_eio].include?(mode)
  gated = read_error || write_probe || reset_write || reset_input || mode == :late_output_hup
  if gated
    ack_read, ack_write = IO.pipe
    ack_read.nonblock = false
  end
  separate_display = both || gated || %i[input_loss deferred_hup output_loss foreground_output_loss].include?(mode)
  display, screen = separate_display ? PTY.open : [input, slave]
  slave.winsize = screen.winsize = [24, 100]
  if write_probe || %i[output_loss foreground_output_loss].include?(mode)
    raise 'stty failed' unless system('stty', '-echo', in: slave)
  end
  original = attributes(slave)
  controller = :input if %i[foreground_loss deferred_hup].include?(mode)
  controller = :output if mode == :foreground_output_loss
  control_slave = { input: slave, output: screen }[controller]
  label = (both || controller) ? "#{mode} (ctty=#{controller || 'none'})" : mode
  label = "#{label} #{command.last}" if mode == :late_output_hup
  errors = Tempfile.create('terminal-loss-stderr')
  pid = fork do
    Process.setsid
    # Acquire a controlling terminal only for the kernel SIGHUP case.
    File.open(control_slave.path, 'r+') if control_slave
    STDIN.reopen(slave)
    STDOUT.reopen(screen)
    STDERR.reopen(errors)
    extra_fds = ack_read ? { 3 => ack_read } : {}
    env = { 'TERM' => 'xterm-256color' }
    env['MOCKUP_TEST_OUTPUT_WRITE'] = '1' if (write_probe || reset_write) && brick
    env['MOCKUP_TEST_RESET_WRITE'] = '1' if reset_write
    env['MOCKUP_TEST_RESET_INPUT'] = '1' if reset_input
    exec(env, *command, extra_fds)
  end

  first = read_frame(display, brick ? '0 paste(s)' : 'Ready for input')
  check_modes(first, true)
  raise 'expected changed tty attributes' if attributes(slave) == original
  # Ctrl+D in raw mode is a byte. A subsequent key must still reach the app.
  input.write("\x04a")
  read_frame(display, brick ? 'key=a' : 'Input accepted')
  # /proc stat supplies both tty_nr and tpgid so the split cases also
  # verify which endpoint can generate the kernel SIGHUP.
  tty, group = File.read("/proc/#{pid}/stat").rpartition(') ').last.split.values_at(4, 5).map(&:to_i)
  expected_tty = control_slave ? [control_slave.stat.rdev, pid] : [0, -1]
  raise "#{label}: unexpected tty/group #{[tty, group]}" unless [tty, group] == expected_tty
  bytes = ''.b
  expected = case mode
             when :hup, :term
               Process.kill(mode == :hup ? 'HUP' : 'TERM', pid)
               mode == :hup ? 129 : 143
             when :eof
               # A canonical VEOF on an empty line makes read return zero
               # while both PTY endpoints are still available for cleanup.
               raise 'stty failed' unless system('stty', 'icanon', 'eof', '^D', in: slave)
               input.write("\x04")
               if brick
                 input.write("b\n")
                 read_frame(display, 'key=b')
                 input.write("q\n")
               end
               0
             when :early_input_eio, :live_input_eio
               input.write('!')
               bytes = read_frame(display, 'read EIO delivered')
               input.close if mode == :early_input_eio
               ack_write.write('x')
               mode == :early_input_eio ? 129 : 1
             when :lose_output_during_reset
               ack_write.write('w')
               input.close
               read_frame(display, 'output write pending')
               display.close
               ack_write.write('x')
               129
             when :lose_input_during_restore
               ack_write.write('r')
               display.close
               read_frame(input, 'input restore pending')
               input.close
               ack_write.write('x')
               129
             when :late_output_hup
               input.close
               read_frame(display, 'caller cleanup pending')
               display.close
               ack_write.write('x')
               129
             when :input_first
               input.close
               display.close
               129
             when :output_first
               display.close
               input.close
               129
             when :concurrent
               close_concurrently(input, display)
               129
             when :output_loss, :foreground_output_loss
               display.close
               129
             when :output_redraw, :live_output_eio
               ack_write.write(mode == :live_output_eio ? 'e' : 'w')
               input.write('b')
               bytes = read_frame(display, 'output write pending')
               display.close if mode == :output_redraw
               ack_write.write('x')
               mode == :output_redraw ? 129 : 1
             when :foreground_loss, :deferred_hup, :no_signal_loss, :input_loss
               input.close
               129
             end

  _, status = Timeout.timeout(8, Timeout::Error, "#{label}: runner did not exit within 8s") { Process.wait2(pid) }
  pid = nil
  errors.rewind
  diagnostic = errors.read
  unless status.exited? && status.exitstatus == expected
    raise "#{label}: expected normal exit #{expected}, got #{status.inspect}: #{diagnostic}"
  end
  raise 'termios changed' if !input.closed? && attributes(slave) != original
  # After wait, close the supervisor's slave copy so the output drain ends.
  screen.close
  if !display.closed?
    begin
      Timeout.timeout(8) { loop { bytes << display.readpartial(4096) } }
    rescue Errno::EIO, EOFError
      check_modes(bytes, false)
      if mode == :deferred_hup && !bytes.include?('caller unmasked SIGHUP')
        raise 'runner skipped caller cleanup'
      end
    end
  end
  if command.include?('--defer-hup') && display.closed?
    raise "missing caller cleanup or unexpected stderr: #{diagnostic}" unless diagnostic == "caller unmasked SIGHUP\n"
  elsif mode == :late_output_hup
    raise "unexpected caller stderr: #{diagnostic}" unless diagnostic == "caller cleanup finished\n"
  elsif mode == :live_input_eio
    raise "missing read EIO diagnostic: #{diagnostic}" unless diagnostic.include?('fixture read EIO')
  elsif mode == :live_output_eio
    marker = brick ? 'fdWriteBuf' : 'fixture write EIO'
    raise "missing write error: #{diagnostic}" unless diagnostic.include?(marker)
  else
    raise "unexpected stderr for #{label}: #{diagnostic}" unless diagnostic.empty?
  end
  puts "PASS #{brick ? 'Brick' : 'player'} #{label} (exit #{expected})"
ensure
  if pid
    begin
      Process.kill('KILL', pid)
    rescue Errno::ESRCH
      # The child exited between the timeout and teardown.
    end
    Process.wait(pid)
  end
  if errors
    errors.close
    File.unlink(errors.path)
  end
  [input, slave, display, screen, ack_read, ack_write].compact.uniq.each { |io| io.close unless io.closed? }
end

kit = File.expand_path('..', __dir__)
brick = !ARGV.empty?
command = brick ? ARGV : ['node', "#{kit}/player/terminal.mjs", "#{kit}/test/runtime/bindings.json"]
%i[hup term eof input_loss no_signal_loss foreground_loss output_loss foreground_output_loss].each do |mode|
  check_case(mode, brick, command)
end

%i[input_first output_first concurrent].product([nil, :input, :output]).each do |mode, controller|
  check_case(mode, brick, command, controller: controller)
end

# Force the poll-first ordering. Returning to a caller that unmasks a pending
# kernel SIGHUP must still give waitpid a normal exit of 129.
check_case(:deferred_hup, true, command + ['--defer-hup']) if brick

unless brick
  probe = ['node', '--import', "#{kit}/test/runtime/input-read-error.mjs", *command.drop(1)]
  %i[early_input_eio live_input_eio].each { |mode| check_case(mode, false, probe) }
end

output_probe = brick ? command : ['node', '--import', "#{kit}/test/runtime/output-write-error.mjs", *command.drop(1)]
%i[output_redraw live_output_eio].each { |mode| check_case(mode, brick, output_probe) }

# The second master goes away after cleanup has already selected it for
# restoration. The probe resumes the real write or tcsetattr on that fd.
check_case(:lose_output_during_reset, brick, output_probe)
check_case(:lose_input_during_restore, brick, output_probe)

if brick
  # Close stdout only once runTerminal has unwound to a caller's finally.
  %w[--late-output-hup --custom-output-hup --scoped-output-hup].each do |probe|
    check_case(:late_output_hup, true, command + [probe], controller: :output)
  end
  check_case(:input_loss, true, command, controller: :output)
  # The non-controlling peer wakes poll first. Only the second close
  # generates the HUP that the caller will unmask after runTerminal.
  check_case(:lose_output_during_reset, true, command + ['--defer-hup'], controller: :output)
  check_case(:lose_input_during_restore, true, command + ['--defer-hup'], controller: :input)
end
