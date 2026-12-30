# Linux PTYs, Ruby stdlib and stty. Keep the supervisor outside the child's
# session so the kernel hangup cannot kill the observer or erase its status.
require 'pty'
require 'io/console'
require 'io/nonblock'
require 'socket'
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

# The caller samples its own mask and pending SIGINT before waiting for
# acknowledgement. The supervisor checks SIGHUP separately.
def checkpoint_mask(control, marker, pending_int, pid)
  line = Timeout.timeout(8) { control.gets }
  match = /\A(\d+) INT=(pending|clear) TID=(\d+) #{Regexp.escape(marker)}\n\z/.match(line)
  raise "expected mask and #{marker.inspect}, received #{line.inspect}" unless match
  expected = pending_int ? 'pending' : 'clear'
  raise "#{marker}: expected SIGINT #{expected}, saw #{match[2]}" unless match[2] == expected
  if pending_int
    # sigpending includes both queues. Check only SIGINT in the kernel fields
    # because the concurrent SIGHUP has a separate lifecycle.
    tid = match[3]
    fields = File.read("/proc/#{pid}/task/#{tid}/status").scan(/^(SigPnd|ShdPnd):\s*(\h+)$/).to_h
    private_bit, shared_bit = %w[SigPnd ShdPnd].map do |field|
      Integer(fields.fetch(field), 16)[Signal.list.fetch('INT') - 1]
    end
    queues = { thread: [1, 0], process: [0, 1], both: [1, 1] }.fetch(pending_int)
    unless [private_bit, shared_bit] == queues
      raise "#{marker}: TID #{tid} SIGINT SigPnd/ShdPnd #{[private_bit, shared_bit]}, expected #{queues}"
    end
  end
  Integer(match[1], 10)
end

def hup_state(pid)
  fields = File.read("/proc/#{pid}/status").scan(/^(SigIgn|SigCgt|SigPnd|ShdPnd):\s*(\h+)$/).to_h
  bits = ->(field) { Integer(fields.fetch(field), 16) }
  disposition = if bits.call('SigIgn').odd?
                  :ignore
                elsif bits.call('SigCgt').odd?
                  :catch
                else
                  :default
                end
  [disposition, (bits.call('SigPnd') | bits.call('ShdPnd')).odd?]
end

def assert_hup_state(pid, label, observed_mask, mask, disposition, pending: nil)
  observed_handler, observed_pending = hup_state(pid)
  return if observed_mask == mask && Array(disposition).include?(observed_handler) &&
            (pending.nil? || observed_pending == pending)
  raise "#{label}: SIGHUP mask/handler/pending #{[observed_mask, observed_handler, observed_pending]}, " \
        "expected mask #{mask}, handler #{disposition}, pending #{pending.inspect}"
end

def check_case(mode, brick, command, controller: nil, inherited: nil, second_hup: false,
               initial_mask: nil, pending_int: false)
  both = %i[input_first output_first concurrent].include?(mode)
  input, slave = PTY.open
  reset_write = mode == :lose_output_during_reset
  reset_input = mode == :lose_input_during_restore
  read_error = %i[early_input_eio live_input_eio].include?(mode)
  write_probe = %i[output_redraw live_output_eio].include?(mode)
  caller_gate = %i[early_controlling_hup late_controlling_hup].include?(mode)
  gated = read_error || write_probe || reset_write || reset_input || caller_gate
  if gated
    # The caller reports readiness on fd 3 because either tty may be gone.
    child_control, parent_control = caller_gate ? UNIXSocket.pair : IO.pipe
    child_control.nonblock = false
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
  label = "#{label} #{command.last}" if caller_gate
  label = "#{label} inherited=#{inherited}" if inherited
  label = "#{label} initial_mask=0x#{initial_mask.to_s(16)}" if initial_mask
  label = "#{label} pending SIGINT=#{pending_int}" if pending_int
  errors = Tempfile.create('terminal-loss-stderr')
  pid = fork do
    Process.setsid
    # Acquire a controlling terminal only for the kernel SIGHUP case.
    File.open(control_slave.path, 'r+') if control_slave
    STDIN.reopen(slave)
    STDOUT.reopen(screen)
    STDERR.reopen(errors)
    extra_fds = child_control ? { 3 => child_control } : {}
    env = { 'TERM' => 'xterm-256color' }
    env['MOCKUP_TEST_OUTPUT_WRITE'] = '1' if (write_probe || reset_write) && brick
    env['MOCKUP_TEST_RESET_WRITE'] = '1' if reset_write
    env['MOCKUP_TEST_RESET_INPUT'] = '1' if reset_input
    exec(env, *command, extra_fds)
  end

  read_mask = ->(marker) { checkpoint_mask(parent_control, marker, pending_int, pid) }
  custom = %i[custom blocked_custom].include?(inherited)
  info_once = %w[--info-once-hup --info-once-scoped-hup].include?(command.last)
  native_once = %w[--native-info-once-hup --native-info-once-scoped-hup].include?(command.last)
  once = native_once || info_once || %w[--once-hup --once-scoped-hup].include?(command.last)
  info = info_once || %w[--info-hup --info-scoped-hup].include?(command.last)
  native_records = case command.last
                   when '--native-info-hup', '--native-info-scoped-hup',
                        '--native-info-once-hup', '--native-info-once-scoped-hup'
                     records = []
                     records << "SIGHUP SI_KERNEL\n" if mode == :late_controlling_hup
                     records << "SIGHUP SI_USER from supervisor\n"
                     native_once ? records.take(1) : records
                   when '--native-hup', '--native-scoped-hup'
                     ["caller handled SIGHUP\n"]
                   else
                     []
                   end
  if inherited
    mask = read_mask.call('before takeover')
    if initial_mask && mask != initial_mask
      raise "#{label}: before takeover expected full mask #{initial_mask}, saw #{mask}"
    end
    disposition, pending = hup_state(pid)
    if custom && mask[Signal.list.fetch('USR2') - 1].zero?
      raise "#{label}: missing unrelated blocked SIGUSR2 at startup"
    end
    blocked = %i[blocked blocked_ignored blocked_custom].include?(inherited)
    initial_handler = case inherited
                      when :custom, :blocked_custom then :catch
                      when :ignored, :blocked_ignored then :ignore
                      else :default
                      end
    unless mask.odd? == blocked && disposition == initial_handler && !pending
      raise "#{label}: unexpected initial SIGHUP state #{[mask, disposition, pending]}"
    end
    parent_control.write('x')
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
               parent_control.write('x')
               mode == :early_input_eio ? 129 : 1
             when :lose_output_during_reset
               parent_control.write('w')
               input.close
               read_frame(display, 'output write pending')
               display.close
               parent_control.write('x')
               129
             when :lose_input_during_restore
               parent_control.write('r')
               display.close
               read_frame(input, 'input restore pending')
               input.close
               parent_control.write('x')
               129
             when :early_controlling_hup, :late_controlling_hup
               controlling, peer = controller == :input ? [input, display] : [display, input]
               late = mode == :late_controlling_hup
               first_master, second_master = late ? [peer, controlling] : [controlling, peer]
               first_master.close
               observed = read_mask.call('caller cleanup pending')
               if inherited
                 cli_guard = late && command.last == '--inspect-hup'
                 returned = cli_guard && disposition == :default ? :ignore : disposition
                 assert_hup_state(pid, label, observed, mask, returned, pending: false)
               end
               if custom && !File.binread(errors.path).empty?
                 raise "#{label}: caller handler ran before the second close"
               end
               second_master.close
               parent_control.write('x')
               if inherited
                 observed = read_mask.call('second master closed')
                 if command.last == '--checkpoint-window-hup'
                   live = Integer(File.read("/proc/#{pid}/status")[/^SigBlk:\s*(\h+)$/, 1], 16)
                   int_bit = 1 << (Signal.list.fetch('INT') - 1)
                   unless (mask & int_bit).zero? && (live & int_bit).positive?
                     raise "#{label}: expected temporary SIGINT block during acknowledgement, saw #{live}"
                   end
                 end
                 # The caller owns a late HUP. Linux may queue a blocked
                 # ignored signal too, so leave that one bit unconstrained.
                 pending = if late && blocked
                             true unless returned == :ignore
                           elsif !(late && custom)
                             # An unblocked caller callback can still be in flight.
                             false
                           end
                 # An unblocked one-shot action may already have reset to default.
                 # Sample its final disposition after the callback acknowledges delivery.
                 possible_handlers = once && late && !blocked ? [:catch, :default] : returned
                 assert_hup_state(pid, label, observed, mask, possible_handlers, pending: pending)
                 if custom && (!late || blocked) && !File.binread(errors.path).empty?
                   raise "#{label}: unexpected caller delivery before unblocking or fresh HUP"
                 end
                 # An early kernel HUP belonged to Brick. Send a distinct HUP
                 # to identify the restored callback. A late close supplies its own.
                 Process.kill('HUP', pid) if custom && !late
                 parent_control.write('x')
                 if custom
                   unless native_records.empty?
                     observed = read_mask.call('native delivery enabled')
                     # The caller temporarily unblocks only HUP to receive its callback.
                     delivery_mask = mask & ~(1 << (Signal.list.fetch('HUP') - 1))
                     unless observed == delivery_mask
                       raise "#{label}: delivery expected full mask #{delivery_mask}, saw #{observed}"
                     end
                     native_records.each_index do |i|
                       # Only send a follow-up HUP after observing the first callback.
                       Process.kill('HUP', pid) if i.positive?
                       records = Timeout.timeout(8) do
                         loop do
                           lines = File.binread(errors.path).lines
                           break lines if lines.size > i
                           sleep 0.001
                         end
                       end
                       unless records == native_records.take(i + 1)
                         raise "#{label}: unexpected native delivery #{records.inspect}"
                       end
                     end
                     parent_control.write('x')
                   end
                   observed = read_mask.call('callback completed')
                   assert_hup_state(pid, label, observed, mask, once ? :default : :catch, pending: false)
                   if info && !once
                     # The first delivery is acknowledged before sending another
                     # ordinary signal, which could otherwise coalesce with it.
                     Process.kill('HUP', pid)
                     parent_control.write('x')
                     observed = read_mask.call('callback completed')
                     assert_hup_state(pid, label, observed, mask, :catch, pending: false)
                   end
                   if second_hup
                     Process.kill('HUP', pid) # Child stays at the checkpoint with SIGHUP unblocked.
                   else
                     parent_control.write('x')
                   end
                 end
               end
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
               parent_control.write(mode == :live_output_eio ? 'e' : 'w')
               input.write('b')
               bytes = read_frame(display, 'output write pending')
               display.close if mode == :output_redraw
               parent_control.write('x')
               mode == :output_redraw ? 129 : 1
             when :foreground_loss, :deferred_hup, :no_signal_loss, :input_loss
               input.close
               129
             end

  _, status = Timeout.timeout(8, Timeout::Error, "#{label}: runner did not exit within 8s") { Process.wait2(pid) }
  pid = nil
  errors.rewind
  diagnostic = errors.read
  callback_record = if info
                      "CatchInfo #{Signal.list.fetch('HUP')} 0 NoSignalSpecificInfo\n"
                    elsif custom
                      "caller handled SIGHUP\n"
                    else
                      ''
                    end
  callback_count = info && !once ? 2 : 1
  callbacks = native_records.empty? ? callback_record * callback_count : native_records.join
  if second_hup
    unless status.signaled? && status.termsig == Signal.list.fetch('HUP') && diagnostic == callbacks
      raise "#{label}: second HUP expected signal termination after one callback, got #{status.inspect}: #{diagnostic}"
    end
    puts "PASS Brick #{label} (second HUP terminated by signal)"
    return
  end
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
  elsif caller_gate
    expected_log = callbacks + "caller cleanup finished\n"
    raise "#{label}: unexpected caller stderr: #{diagnostic}" unless diagnostic == expected_log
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
  [input, slave, display, screen, child_control, parent_control].compact.uniq.each { |io| io.close unless io.closed? }
end

# Start all RTS threads with a known mask. Assert its exact value before
# takeover so a startup change cannot silently become the expected baseline.
def check_inherited_sigint(command, pending_int: false)
  pending_int = :process if pending_int == true # The original process-directed fixture option.
  probe_args = %i[thread both].include?(pending_int) ? ['--thread-pending-sigint'] : []
  %i[custom blocked_custom].each do |policy|
    signals = %w[INT USR2]
    signals << 'HUP' if policy == :blocked_custom
    mask = signals.sum { |name| 1 << (Signal.list.fetch(name) - 1) }
    env = ['env', '--default-signal', "--block-signal=#{signals.join(',')}"]
    # Queue a process-directed interrupt exactly once while still blocked.
    env += ['sh', '-c', 'kill -s INT "$$" && exec "$@"', 'queue-sigint'] if %i[process both].include?(pending_int)
    %i[input output].product(%i[early_controlling_hup late_controlling_hup],
                             %w[--native-info-once-hup --native-info-once-scoped-hup]).each do |ctl, order, probe|
      check_case(order, true, [*env, *command, *probe_args, probe], controller: ctl, inherited: policy,
                 initial_mask: mask, pending_int: pending_int)
    end
  end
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
  # Close the controlling master only once the runner has unwound to the caller.
  %i[input output].product(%w[--late-hup --scoped-hup]).each do |controller, probe|
    check_case(:late_controlling_hup, true, command + [probe], controller: controller)
  end
  check_case(:input_loss, true, command, controller: :output)
  # The non-controlling peer wakes poll first. Only the second close
  # generates the HUP that the caller will unmask after runTerminal.
  check_case(:lose_output_during_reset, true, command + ['--defer-hup'], controller: :output)
  check_case(:lose_input_during_restore, true, command + ['--defer-hup'], controller: :input)

  # The announced mask must survive a different live mask at the same marker.
  check_case(:early_controlling_hup, true,
             ['env', '--default-signal=HUP,INT', '--block-signal=HUP', *command, '--checkpoint-window-hup'],
             controller: :input, inherited: :blocked)

  check_inherited_sigint(command)
  check_inherited_sigint(command, pending_int: :process)
  check_inherited_sigint(command, pending_int: :thread)
  check_inherited_sigint(command, pending_int: :both)

  # GNU env sets the policy before exec. All new RTS threads inherit the mask.
  policies = {
    blocked: %w[--default-signal=HUP --block-signal=HUP],
    ignored: %w[--default-signal=HUP --ignore-signal=HUP],
    blocked_ignored: %w[--ignore-signal=HUP --block-signal=HUP],
    # A custom disposition must be installed inside the probe, after exec.
    custom: %w[--default-signal=HUP --block-signal=USR2],
    blocked_custom: %w[--default-signal=HUP --block-signal=HUP,USR2],
  }
  policies.each do |policy, options|
    probes = if %i[custom blocked_custom].include?(policy)
               %w[--custom-hup --custom-scoped-hup --once-hup --once-scoped-hup
                  --info-hup --info-scoped-hup --info-once-hup --info-once-scoped-hup
                  --mask-hup --mask-scoped-hup --native-hup --native-scoped-hup
                  --native-info-hup --native-info-scoped-hup
                  --native-info-once-hup --native-info-once-scoped-hup]
             else
               %w[--inspect-hup --inspect-scoped-hup]
             end
    %i[input output].product(%i[early_controlling_hup late_controlling_hup], probes).each do |controller, mode, probe|
      launch = ['env', *options, *command, probe]
      check_case(mode, true, launch, controller: controller, inherited: policy)
      if policy == :custom && %w[--once-scoped-hup --info-once-scoped-hup
                                 --native-info-once-hup --native-info-once-scoped-hup].include?(probe)
        check_case(mode, true, launch, controller: controller, inherited: policy, second_hup: true)
      end
    end
  end
end
