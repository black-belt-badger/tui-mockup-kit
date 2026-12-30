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

def check_case(mode, brick, command)
  input, slave = PTY.open
  read_error = %i[early_input_eio live_input_eio].include?(mode)
  if read_error
    ack_read, ack_write = IO.pipe
    ack_read.nonblock = false
  end
  separate_display = read_error || %i[input_loss deferred_hup].include?(mode)
  display, screen = separate_display ? PTY.open : [input, slave]
  slave.winsize = screen.winsize = [24, 100]
  original = attributes(slave)
  controlling = %i[foreground_loss deferred_hup].include?(mode)
  errors = Tempfile.create('terminal-loss-stderr')
  pid = fork do
    Process.setsid
    # Acquire a controlling terminal only for the kernel SIGHUP case.
    File.open(slave.path, 'r+') if controlling
    STDIN.reopen(slave)
    STDOUT.reopen(screen)
    STDERR.reopen(errors)
    extra_fds = read_error ? { 3 => ack_read } : {}
    exec({ 'TERM' => 'xterm-256color' }, *command, extra_fds)
  end

  first = read_frame(display, brick ? '0 paste(s)' : 'Ready for input')
  check_modes(first, true)
  raise 'expected changed tty attributes' if attributes(slave) == original
  # Ctrl+D in raw mode is a byte. A subsequent key must still reach the app.
  input.write("\x04a")
  read_frame(display, brick ? 'key=a' : 'Input accepted')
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
             when :foreground_loss, :deferred_hup, :no_signal_loss, :input_loss
               group = IO.popen(['ps', '-o', 'tpgid=', '-p', pid.to_s], &:read).to_i
               wanted = controlling ? pid : -1
               raise "unexpected foreground group #{group}" unless group == wanted
               input.close
               129
             end

  _, status = Timeout.timeout(8) { Process.wait2(pid) }
  pid = nil
  errors.rewind
  diagnostic = errors.read
  unless status.exited? && status.exitstatus == expected
    raise "#{mode}: expected normal exit #{expected}, got #{status.inspect}: #{diagnostic}"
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
  if mode == :live_input_eio
    raise "missing read EIO diagnostic: #{diagnostic}" unless diagnostic.include?('fixture read EIO')
  else
    raise "unexpected stderr for #{mode}: #{diagnostic}" unless diagnostic.empty?
  end
  puts "PASS #{brick ? 'Brick' : 'player'} #{mode} (exit #{expected})"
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
%i[hup term eof input_loss no_signal_loss foreground_loss].each do |mode|
  check_case(mode, brick, command)
end

# Force the poll-first ordering. Returning to a caller that unmasks a pending
# kernel SIGHUP must still give waitpid a normal exit of 129.
check_case(:deferred_hup, true, command + ['--defer-hup']) if brick

unless brick
  probe = ['node', '--import', "#{kit}/test/runtime/input-read-error.mjs", *command.drop(1)]
  %i[early_input_eio live_input_eio].each { |mode| check_case(mode, false, probe) }
end
