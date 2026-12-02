require_relative 'image_support'

format = ARGV.fetch(1,'HFS+')
raise 'Unsupported test format' unless ['HFS+','APFS','ExFAT','MS-DOS FAT32'].include?(format)
cycles = Integer(ARGV.fetch(0,'6'))
raise 'Choose at least one cycle' if cycles < 1
workspace('unmounter-soak-') do |dir|
  dir = File.realpath(dir)
  image = File.join(dir,'private.dmg')
  mount = File.join(dir,'volume')
  name = 'UM'+SecureRandom.hex(4).upcase
  run!('/usr/bin/hdiutil','create','-quiet','-size',(format == 'ExFAT' ? '40m' : '96m'),'-fs',format,'-volname',name,image)
  engine = TestImage.new(image)
  previous = nil
  begin
    cycles.times do |index|
      attach_image(engine,image,mount,format)
      disk = engine.inventory.fetch(0)
      raise 'Unexpected volume' unless disk[:name] == name && disk[:mounts].size == 1 && File.identical?(disk[:mounts].first,mount)
      file = File.join(mount,"café #{name}.bin")
      raise 'File mismatch on remount' if previous && Digest::SHA256.file(file).hexdigest != previous
      bytes = SecureRandom.random_bytes(128*1024)
      File.binwrite(file,bytes)
      # Alternate between a clean eject and a writer holding a real writable descriptor.
      reader, ready = IO.pipe
      child = nil
      begin
        if index.odd?
          child = fork do
            reader.close
            File.open(file,'ab') do |f|
              ready.write('1');ready.close
              sleep 2
              f.write('completed'); f.fsync
            end
            exit! 0
          end
          ready.close
          raise 'Writer did not start' unless reader.read(1)=='1'
          bytes += 'completed'
        end
        raise 'Eject failed' unless engine.eject(disk[:id],disk[:token]) == 'Safe to unplug.'
        if child
          _,status = Process.waitpid2(child);child=nil
          raise 'Writer interrupted' unless status.success?
        end
      ensure
        [reader,ready].each { |io| io.close unless io.closed? }
        if child
          Process.waitpid(child) rescue nil
        end
      end
      raise 'Volume still mounted' if File.exist?(file)
      previous=Digest::SHA256.hexdigest(bytes)
      puts "PASS eject #{index+1}/#{cycles}"
    end
    attach_image(engine,image,mount,format,true)
    raise 'Final hash mismatch' unless Digest::SHA256.file(File.join(mount,"café #{name}.bin")).hexdigest == previous
    puts "PASS #{cycles} SHA-256 comparisons after remount"
  ensure
    id=engine.image_device
    run!('/usr/bin/hdiutil','detach',id) if id
  end
end
