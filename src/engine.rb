require 'json'
require 'digest'
require 'open3'
require 'fileutils'
require 'rexml/document'

class Unmounter
  DISK = '/usr/sbin/diskutil'
  def initialize(parent_pid = nil)
    @parent_pid = parent_pid
  end

  def check_parent
    if @parent_pid && Process.ppid != @parent_pid
      raise 'The app closed. The eject operation stopped.'
    end
  end

  def capture(*args)
    Open3.capture3(*args, :chdir => '/')
  end

  def decode(e)
    case e.name
    when 'dict' then e.elements.to_a.each_slice(2).map { |k,v| [k.text, decode(v)] }.to_h
    when 'array' then e.elements.map { |v| decode(v) }
    when 'integer' then e.text.to_i
    when 'true' then true
    when 'false' then false
    else e.text.to_s
    end
  end

  def plist(*args)
    out, err, status = capture(*args)
    raise(err.strip.empty? ? 'macOS could not read the disk information.' : err.strip) unless status.success?
    decode(REXML::Document.new(out).root.elements[1])
  end

  def media_entries
    plist('/usr/sbin/ioreg','-a','-r','-c','IOMedia','-d','1').select { |x| x['Whole'] }.map { |x| [x['BSD Name'], x] }.to_h
  end

  def registry
    media_entries.transform_values { |v| v.fetch('IORegistryEntryID').to_s }
  end

  def physical_disks
    plist(DISK,'list','-plist','physical').fetch('WholeDisks')
  end

  def inventory
    entries = media_entries
    disks = plist(DISK,'list','-plist')['AllDisksAndPartitions']
    physical = physical_disks
    boot = plist(DISK,'info','-plist','/')
    startup = [boot['DeviceIdentifier'], boot['ParentWholeDisk']] + Array(boot['APFSPhysicalStores']).map { |s| s['APFSPhysicalStore'] }
    physical.map do |id|
      next unless id =~ /\Adisk\d+\z/ && entries[id] && startup.compact.none? { |s| s == id || s.start_with?(id+'s') }
      disk = disks.find { |d| d['DeviceIdentifier'] == id } or next
      entry = entries.fetch(id)
      next unless disk['OSInternal'] == false || (entry['Removable'] && entry['Ejectable'])
      media = entry['IORegistryEntryName'].to_s.sub(/ Media\z/,'')
      parts = [disk] + Array(disk['Partitions'])
      devices = parts.map { |p| p['DeviceIdentifier'] }
      containers = disks.select { |d| Array(d['APFSPhysicalStores']).any? { |s| devices.include?(s['DeviceIdentifier']) } }
      next if containers.any? { |d| d['APFSPhysicalStores'].any? { |s| !devices.include?(s['DeviceIdentifier']) } }
      volumes = parts + containers.flat_map { |d| Array(d['APFSVolumes']) }
      mounts = volumes.map { |v| v['MountPoint'] }.compact.reject(&:empty?)
      next if mounts.any? { |m| m == '/' || m.start_with?('/System/') }
      # Keep the display name after an unmount while the device is still attached.
      names = volumes.reject { |v| v['Content'] == 'EFI' }.map { |v| v['VolumeName'] }.compact.reject(&:empty?).uniq
      {id: id, token: entry.fetch('IORegistryEntryID').to_s, name: names.empty? ? media : names.join(' · '), media: media, size: disk['Size'], mounts: mounts}
    end.compact
  end

  def selected(id, token)
    check_parent
    inventory.find { |d| d[:id] == id && d[:token] == token } or raise 'The selected drive changed or disconnected. Refresh the drive list.'
  end

  def holders(mounts)
    result = {}
    mounts.each do |mount|
      out, err, status = capture('/usr/sbin/lsof','-nP','-o','-F0pcuftaioDn','+f','--',mount)
      unless err.strip.empty? && (status.success? || (status.exitstatus == 1 && out.empty?))
        raise "Could not inspect open files on #{mount}. Keep the drive connected."
      end
      holder = nil
      fd = nil
      out.b.split(0.chr).each do |raw|
        line = raw.sub(/\A\n/,'').force_encoding('UTF-8').scrub
        key, value = line[0], line[1..-1]
        case key
        when 'p'
          holder = (result[value.to_i] ||= {handles: []})
        when 'c' then holder[:name] = value
        when 'u' then holder[:uid] = value.to_i
        when 'f'
          fd = {fd: value}
          holder[:handles] << fd
        when 'a' then fd[:access] = value if fd
        when 'n' then fd[:name] = value if fd
        when 't' then fd[:type] = value if fd
        when 'i','o','D' then fd[key] = value if fd
        end
      end
    end
    result
  end

  def identity(pid)
    out, _, status = capture('/bin/ps','-p',pid.to_s,'-o','uid=,lstart=,comm=')
    status.success? ? out.strip : nil
  end

  AIRDROP = %r{\A/System/Library/PrivateFrameworks/FinderKit\.framework/(?:Versions/[^/]+/)?PlugIns/AirDrop\.appex/Contents/MacOS/AirDrop\z}
  FINDER = '/System/Library/CoreServices/Finder.app/Contents/MacOS/Finder'

  # A changing offset, inode or descriptor can indicate a copy *from* a drive.
  # An open writer can have pending data even during a quiet sample.
  COPY_TOOLS = %w[cp mv ditto rsync scp sftp dd asr backupd]
  def sample(id, token)
    current = selected(id, token)
    first = holders(current[:mounts])
    return {} if first.empty?
    sleep 1
    second = holders(selected(id, token)[:mounts])
    second.each do |pid, h|
      writable = h[:handles].any? { |fd| %w[w u].include?(fd[:access]) }
      changing = first[pid] != h
      # pread(), mmap(), and a paused stream may never advance a visible offset.
      # Only directories can be treated as incidental for arbitrary processes.
      passive = h[:handles].any? && h[:handles].all? do |fd|
        fd[:type] == 'DIR' && (fd[:fd] == 'cwd' || fd[:access] == 'r')
      end
      if !passive && h[:name] == 'AirDrop'
        path, _, ok = capture('/bin/ps','-p',pid.to_s,'-o','comm=')
        passive = ok.success? && AIRDROP.match?(path.strip) && h[:handles].all? { |fd| fd[:fd] == 'txt' && fd[:type] == 'REG' }
      end
      h[:busy] = writable || changing || !passive || COPY_TOOLS.include?(h[:name])
      h[:moving] = changing
    end
  end

  def idle_holders(id, token)
    quiet = 0
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    loop do
      current = sample(id, token)
      busy = current.values.select { |h| h[:busy] }
      return current if busy.empty?
      quiet = busy.any? { |h| h[:moving] } ? 0 : quiet + 1
      if quiet >= 12 || Process.clock_gettime(Process::CLOCK_MONOTONIC) - started >= 90
        names = busy.map { |h| h[:name] }.uniq.join(', ')
        raise "#{names} still has a file open that may contain pending work. Keep the drive connected."
      end
    end
  end

  def release(pid, holder, original_identity, attempts)
    check_parent
    return if holder[:busy]
    return unless holder[:uid] == Process.uid && pid > 1 && original_identity && identity(pid) == original_identity
    return if [Process.pid, Process.ppid].include?(pid)
    path, _, ok = capture('/bin/ps','-p',pid.to_s,'-o','comm=')
    return unless ok.success?
    path = path.strip
    # A working directory does not establish that an entire application is idle.
    # Finder may handle a normal quit request; leave other apps to the Investigator.
    return unless path == FINDER || AIRDROP.match?(path)
    key = [pid,original_identity]
    if path == FINDER
      unless attempts.key?(key)
        capture('/usr/bin/osascript','-l','JavaScript',File.join(__dir__,'quit.js'),pid.to_s)
        attempts[key] = 1
      end
      return
    end
    return unless holder[:handles].any? && holder[:handles].all? { |h| h[:access] == 'r' || %w[cwd txt rtd].include?(h[:fd]) }
    return unless identity(pid) == original_identity
    signal = attempts[key] < 2 ? 'TERM' : 'KILL'
    Process.kill(signal,pid)
    attempts[key] = signal == 'TERM' ? 2 : 3
  rescue Errno::ESRCH, Errno::EPERM
    nil
  end

  def visible_path(handle)
    raw = handle[:name]
    return raw unless raw && raw.include?(92.chr)
    escapes = {'n'=>10,'r'=>13,'t'=>9,'b'=>8,'f'=>12}
    decoded = raw.gsub(/\\([nrtbf])/) { escapes.fetch($1).chr }
    [raw,decoded].find do |path|
      begin
        File.stat(path).ino.to_s == handle['i']
      rescue SystemCallError
        false
      end
    end || raw
  end

  def parent_chain(pid)
    parents = []
    12.times do
      out, _, ok = capture('/bin/ps','-p',pid.to_s,'-o','ppid=')
      pid = out.to_i
      break unless ok.success? && pid > 1 && !parents.include?(pid)
      parents << pid
    end
    parents
  end

  def app_on_drive(executable, mounts)
    return unless mounts.any? { |mount| executable.start_with?(mount + '/') }
    bundle, inside = executable.split('.app/', 2)
    return unless inside && inside.start_with?('Contents/')
    {bundle: bundle + '.app', label: File.basename(bundle), main: inside.match?(%r{\AContents/MacOS/[^/]+\z})}
  end

  def inspect_drive(id, token)
    mounts = selected(id, token)[:mounts]
    sample(id, token).map do |pid, row|
      who = identity(pid)
      next unless who
      files = row[:handles].map { |h| h.slice(:fd,:type,:access,:name,'D','i') }
      fingerprint = Digest::SHA256.hexdigest(JSON.generate([token,pid,who,files]))
      path, _, ok = capture('/bin/ps','-p',pid.to_s,'-o','comm=')
      path = path.strip
      safe_target = ok.success? && path.start_with?('/') && pid > 1 && row[:uid] == Process.uid &&
        ![Process.pid,Process.ppid].include?(pid) &&
        (!path.match?(%r{\A/(System/|usr/libexec/|usr/sbin/|sbin/)}) || path == FINDER || AIRDROP.match?(path))
      {pid: pid, name: row[:name], program: path, app_on_drive: app_on_drive(path, mounts), parents: parent_chain(pid), proof: fingerprint,
       moving: row[:moving], writable: files.any? { |h| %w[w u].include?(h[:access]) },
       folders: files.all? { |h| h[:type] == 'DIR' }, mapped: files.any? { |h| h[:fd] == 'txt' },
       controllable: safe_target && !COPY_TOOLS.include?(row[:name]), paths: files.map { |h| visible_path(h) }.compact.uniq}
    end.compact
  end

  def reviewed_action(id, token, pid_text, proof, action)
    pid = Integer(pid_text)
    who = identity(pid)
    row = inspect_drive(id, token).find { |r| r[:pid] == pid && r[:proof] == proof }
    raise 'What is open has changed. Check the drive again to see what is using it now.' unless row
    raise 'This process is managed by macOS. Leave it running and try ejecting again.' unless row[:controllable]
    raise 'Files are changing. Let the transfer finish, then check again.' if row[:moving]
    selected(id, token)
    raise 'That app has already closed.' unless who && who == identity(pid)
    if action == 'force'
      Process.kill('KILL',pid)
    elsif action == 'quit-and-eject'
      raise 'Choose the main app before asking it to quit.' unless row.dig(:app_on_drive, :main)
      reply, _, ok = capture('/usr/bin/osascript','-l','JavaScript',File.join(__dir__,'quit.js'),pid.to_s,'reviewed-app')
      raise 'The app did not accept the quit request. Open it and check for a save or shutdown prompt.' unless ok.success? && reply.strip == 'requested'
      16.times do
        return eject_selected(id, token) if identity(pid) != who
        sleep 0.5
      end
      raise 'The app is still open. Check it for a save or shutdown prompt, then try ejecting again.'
    elsif action == 'quit'
      reply, _, ok = capture('/usr/bin/osascript','-l','JavaScript',File.join(__dir__,'quit.js'),pid.to_s)
      raise 'The app declined to quit. Open it to check for a save prompt.' if reply.strip == 'declined'
      if ok.success? && reply.strip != 'requested'
        raise 'That app has already closed.' unless identity(pid) == who
        Process.kill('TERM',pid)
      end
      raise 'Could not ask this app to quit.' unless ok.success?
    else
      raise 'Unknown action.'
    end
    true
  end

  def with_drive_lock(id, token)
    selected(id, token)
    cache = File.join(Dir.home,'Library','Caches','pt.tiago.the-unmounter')
    FileUtils.mkdir_p(cache, mode: 0700)
    File.open(File.join(cache,id+'.lock'),File::RDWR | File::CREAT | File::NOFOLLOW,0600) do |lock|
      raise 'An eject is already running for this drive.' unless lock.flock(File::LOCK_EX | File::LOCK_NB)
      yield
    end
  end

  def eject(id, token)
    with_drive_lock(id, token) { eject_selected(id, token) }
  end

  def image_dependencies(mounts)
    return [] if mounts.empty?
    images = plist('/usr/bin/hdiutil','info','-plist').fetch('images', [])
    images.select do |image|
      [image['image-path'], image['shadow-path']].compact.any? do |path|
        mounts.any? { |mount| path.start_with?(mount + '/') }
      end
    end
  end

  def detach_readonly_images(id, token)
    image_dependencies(selected(id, token)[:mounts]).each do |image|
      next unless image['writeable'] == false && !image['shadow-path'] && image['owner-uid'] == Process.uid
      nodes = image.fetch('system-entities', []).map { |entity| entity['dev-entry'] }
      device = nodes.compact.find { |node| node.match?(%r{\A/dev/disk\d+\z}) }
      next unless device
      mounts = selected(id, token)[:mounts]
      next unless image_dependencies(mounts).include?(image)
      # A normal detach lets macOS refuse if something still needs the image.
      capture('/usr/bin/hdiutil','detach',device)
    end
  end

  def force_eject(id, token)
    with_drive_lock(id, token) do
      detach_readonly_images(id, token)
      before = selected(id, token)[:mounts]
      first = holders(before)
      sleep 1
      mounts = selected(id, token)[:mounts]
      raise 'The mounted volumes changed. Check again before using Force Eject.' unless mounts == before
      last = holders(mounts)
      unsafe = last.any? do |pid, holder|
        first[pid] != holder || COPY_TOOLS.include?(holder[:name]) ||
          holder[:handles].empty? ||
          holder[:handles].any? { |fd| fd[:access] != 'r' && !(fd[:type] == 'DIR' && fd[:fd] == 'cwd') }
      end
      raise 'Force Eject stopped. A file may still be copying, saving, or open for writing. Keep the drive connected.' if unsafe
      unless image_dependencies(mounts).empty?
        raise 'Force Eject stopped. Eject the mounted disk image first, then try again.'
      end
      selected(id, token)
      out, err, status = capture(DISK,'eject', 'force',id)
      raise "Force Eject was not confirmed. Keep the drive connected. #{out.strip} #{err.strip}" unless status.success?
      'Safe to unplug.'
    end
  end

  def eject_selected(id, token)
    detach_readonly_images(id, token)
    idle_holders(id, token)
    selected(id, token)
    out, err, status = capture(DISK,'unmountDisk',id)
    unless status.success?
      attempts = Hash.new(0)
      [1, 2, 4].each do |delay|
        current = selected(id, token)
        first = holders(current[:mounts])
        identities = first.keys.map { |pid| [pid, identity(pid)] }.to_h
        idle_holders(id, token).each do |pid, holder|
          next unless first.key?(pid)
          fresh = holders(selected(id, token)[:mounts])[pid]
          next unless fresh && fresh[:handles] == holder[:handles] && fresh[:uid] == holder[:uid]
          release(pid, holder, identities[pid], attempts)
        end
        sleep(delay)
        idle_holders(id, token)
        selected(id, token)
        out, err, status = capture(DISK,'unmountDisk',id)
        break if status.success?
      end
      unless status.success?
        remaining = holders(selected(id, token)[:mounts]).map { |pid,h| "#{h[:name]} (#{pid})" }.join(', ')
        reason = [out,err].join("\n").lines.map(&:strip).reject(&:empty?).last(3).join(' ')
        raise ["Keep the drive connected.", ("Still open in #{remaining}." unless remaining.empty?), reason].compact.join(' ')
      end
    end
    3.times do |attempt|
      unless selected(id, token)[:mounts].empty?
        raise 'A volume mounted again during eject. Keep the drive connected.'
      end
      out, err, status = capture(DISK,'eject',id)
      return 'Safe to unplug.' if status.success?
      sleep 1 if attempt < 2
    end
    raise "Eject was not confirmed. Keep the drive connected. #{out.strip} #{err.strip}"
  end
end

if $PROGRAM_NAME == __FILE__
  begin
    parent_pid = ARGV.first == '--parent' ? Integer(ARGV.shift(2).last) : nil
    engine = Unmounter.new(parent_pid)
    engine.check_parent
    result = case ARGV.first
    when 'list' then engine.inventory
    when 'inspect' then engine.inspect_drive(*ARGV.drop(1))
    when 'action' then engine.with_drive_lock(ARGV.fetch(1),ARGV.fetch(2)) { engine.reviewed_action(*ARGV.drop(1)) }
    when 'quit-and-eject' then engine.with_drive_lock(ARGV.fetch(1),ARGV.fetch(2)) { engine.reviewed_action(*ARGV.drop(1),'quit-and-eject') }
    when 'force-eject' then engine.force_eject(ARGV.fetch(1),ARGV.fetch(2))
    when 'eject' then engine.eject(ARGV.fetch(1),ARGV.fetch(2))
    else raise 'Unknown operation.'
    end
    puts JSON.generate({result: result})
  rescue StandardError => e
    puts JSON.generate({error: e.message})
    exit 1
  end
end
