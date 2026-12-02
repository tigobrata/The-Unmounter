require_relative 'image_support'
workspace('unmounter-writer-') do |dir|
  dir=File.realpath(dir)
  image=File.join(dir,'private.dmg')
  mount=File.join(dir,'volume')
  name='UM'+SecureRandom.hex(4).upcase
  run!('/usr/bin/hdiutil','create','-quiet','-size','40m','-fs','HFS+','-volname',name,image)
  engine=TestImage.new(image)
  writer=nil
  begin
    attach_image(engine,image,mount,'HFS+')
    disk=engine.inventory.fetch(0)
    raise 'Unexpected image mount' unless File.identical?(mount,disk[:mounts].fetch(0))
    path=File.join(mount,"line\nbreak.txt")
    writer=spawn('/usr/bin/ruby','-e','File.open(ARGV[0],"ab"){|f| loop {f.write("abcd");f.flush;sleep 0.05}}',path,chdir:'/')
    sleep 0.3
    id,token=disk.values_at(:id,:token)
    row=engine.inspect_drive(id,token).find { |v| v[:pid]==writer }
    raise 'Writer not correctly identified' unless row && row[:moving] && row[:writable] && row[:paths].include?(path)
    begin
      engine.reviewed_action(id,token,writer.to_s,row[:proof],'force')
      raise 'Unexpected termination'
    rescue RuntimeError => e
      raise unless e.message.include?('Files are changing')
    end
    Process.kill(0,writer)
    puts 'PASS changing writer and newline filename identified; manual kill refused'
    begin
      engine.reviewed_action(id,token,writer.to_s,'obsolete review','force')
      raise 'Stale review accepted'
    rescue RuntimeError => e
      raise unless e.message.include?('has changed')
    end
    puts 'PASS stale review refused'
  ensure
    if writer
      Process.kill('TERM',writer) rescue nil
      Process.waitpid(writer) rescue nil
    end
    id=engine.image_device
    run!('/usr/bin/hdiutil','detach',id) if id
  end
end
