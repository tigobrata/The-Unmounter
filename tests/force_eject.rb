require_relative 'image_support'

def assert(condition, message)
  raise message unless condition
  puts "PASS #{message}"
end

workspace('unmounter-force-') do |dir|
  image = File.join(dir, 'private.dmg')
  mount = File.join(dir, 'volume')
  name = 'UM' + SecureRandom.hex(4).upcase
  run!('/usr/bin/hdiutil','create','-quiet','-size','96m','-fs','HFS+','-volname',name,image)
  engine = TestImage.new(image)
  begin
    attach_image(engine,image,mount,'HFS+')
    disk = engine.inventory.fetch(0)
    id, token = disk.values_at(:id, :token)
    file = File.join(mount,'data')
    File.binwrite(file,'keep me intact')
    path = File.join(mount, 'child.dmg')
    nested_name = 'UM' + SecureRandom.hex(4).upcase
    run!('/usr/bin/hdiutil','create','-quiet','-size','12m','-fs','HFS+','-volname',nested_name,path)
    run!('/usr/bin/hdiutil','attach','-nobrowse','-readonly',path)
    assert(engine.image_dependencies([mount]).size == 1, 'mounted read-only image on the target detected')
    assert(engine.eject(id, token) == 'Safe to unplug.', 'normal eject detached the read-only child first')

    attach_image(engine,image,mount,'HFS+')
    disk = engine.inventory.fetch(0)
    id, token = disk.values_at(:id, :token)
    assert(File.binread(file) == 'keep me intact', 'backing drive remounted with data intact')

    writer = File.open(file,'ab')
    begin
      engine.force_eject(id,token)
      raise 'Unexpected force eject with writer'
    rescue RuntimeError => e
      assert(e.message.include?('open for writing'), 'Force Eject refuses an open writer')
    ensure
      writer.close
    end

    ready, signal = IO.pipe
    reader = fork do
      ready.close
      File.open(file,'rb') do
        signal.write('1')
        signal.close
        sleep 30
      end
      exit! 0
    end
    begin
      signal.close
      raise 'Reader not ready' unless ready.read(1) == '1'
      assert(engine.force_eject(id,token) == 'Safe to unplug.', 'macOS confirmed force eject with an idle reader')
    ensure
      ready.close
      Process.kill('TERM',reader) rescue nil
      Process.waitpid(reader)
    end
    attach_image(engine,image,mount,'HFS+',true)
    assert(File.binread(file) == 'keep me intact', 'data is intact after force eject and remount')
  ensure
    if defined?(path) && path && File.file?(path)
      nested = TestImage.new(path).image_device
      run!('/usr/bin/hdiutil','detach',nested) if nested
    end
    device = engine.image_device
    run!('/usr/bin/hdiutil','detach',device) if device
  end
end
