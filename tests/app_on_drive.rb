require_relative 'image_support'
engine = Unmounter.new
mount = '/Volumes/Test'
main = mount + '/Test App.app/Contents/MacOS/Test'
helper = mount + '/Test App.app/Contents/XPCServices/Helper.xpc/Contents/MacOS/Helper'
expected = {bundle: mount + '/Test App.app', label: 'Test App', main: true}
raise 'Main executable was not recognized' unless engine.app_on_drive(main, [mount]) == expected
raise 'XPC helper did not map to the containing app' unless engine.app_on_drive(helper, [mount]) == expected.merge(main: false)
raise 'A different volume matched the mount prefix' if engine.app_on_drive(main.sub('/Test/', '/Test Other/'), [mount])
puts 'PASS main app, XPC helper, and unrelated volume recognition'

exit unless ARGV == ['--gui']
workspace('unmounter-external-app-') do |dir|
  image = File.join(dir,'private.dmg')
  target = File.join(dir,'volume')
  name = 'UM' + SecureRandom.hex(4).upcase
  script = File.join(dir,'applet.js')
  File.write(script,'function run() {}')
  run!('/usr/bin/hdiutil','create','-quiet','-size','48m','-fs','HFS+','-volname',name,image)
  engine = TestImage.new(image)
  begin
    attach_image(engine,image,target,'HFS+')
    disk = engine.inventory.fetch(0)
    app = File.join(target,'Disposable Eject Test.app')
    run!('/usr/bin/osacompile','-s','-l','JavaScript','-o',app,script)
    plist = File.join(app,'Contents','Info.plist')
    run!('/usr/libexec/PlistBuddy','-c',"Add :CFBundleIdentifier string pt.tiago.unmounter.test.#{name.downcase}",plist)
    run!('/usr/bin/codesign','--force','--sign','-',app)
    run!('/usr/bin/open','-g',app)
    id, token = disk.values_at(:id,:token)
    row = nil
    8.times do
      row = engine.inspect_drive(id,token).find { |item| item.dig(:app_on_drive,:main) }
      break if row && !row[:moving]
    end
    raise 'Did not find the real app process running from the disk image' unless row && row.dig(:app_on_drive,:label) == 'Disposable Eject Test'
    result = engine.with_drive_lock(id,token) { engine.reviewed_action(id,token,row[:pid].to_s,row[:proof],'quit-and-eject') }
    raise 'Eject did not succeed' unless result == 'Safe to unplug.' && !File.exist?(app)
    puts 'PASS real app running from disposable image was named, quit normally, and disk ejected'
  ensure
    if row && engine.identity(row[:pid]) && engine.identity(row[:pid]).end_with?(app + '/Contents/MacOS/applet')
      Process.kill('TERM',row[:pid]) rescue nil
    end
    dev = engine.image_device
    run!('/usr/bin/hdiutil','detach',dev) if dev
    File.unlink(script)
  end
end
