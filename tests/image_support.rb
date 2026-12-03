require_relative '../src/engine'
require 'tmpdir'
require 'securerandom'
$stdout.sync = true

# Constrain every selected() call to a virtual disk backed by this run's unique image.
class TestImage < Unmounter
  def initialize(image)
    @image = File.realpath(image)
  end

  def image_device
    entry = plist('/usr/bin/hdiutil','info','-plist').fetch('images').find { |v| File.exist?(v['image-path']) && File.identical?(v['image-path'], @image) }
    return unless entry
    node = entry.fetch('system-entities').map { |v| v['dev-entry'] }.compact.find { |v| v.match?(%r{\A/dev/disk\d+\z}) }
    File.basename(node) if node
  end

  def physical_disks
    id = image_device
    return [] unless id && plist(DISK,'info','-plist',id)['VirtualOrPhysical'] == 'Virtual'
    [id]
  end
  # Disk Arbitration can take a moment to release a test image after a writer exits.
  def detach
    delays = [0, 0.5, 1, 2, 4]
    delays.each_with_index do |delay, index|
      sleep(delay) if delay.positive?
      id = image_device
      return unless id
      unless plist(DISK,'info','-plist',id)['VirtualOrPhysical'] == 'Virtual'
        raise "Refusing to detach non-virtual disk #{id}"
      end
      out, err, status = capture('/usr/bin/hdiutil','detach',id)
      return if status.success?
      detail = [out,err].join("\n").strip
      if index == delays.length - 1 || !detail.match?(/resource busy/i)
        raise "Could not detach test image #{id}: #{detail}"
      end
      warn "Test image #{id} is still busy. Retrying normal detach."
    end
  end

end

def run!(*args)
  out, err, status = Open3.capture3(*args)
  raise "#{args.first} failed: #{err} #{out}" unless status.success?
end

def attach_image(engine,image,mount,format,readonly=false)
  args=['/usr/bin/hdiutil','attach','-nobrowse']
  args << '-readonly' if readonly
  if ['ExFAT','MS-DOS FAT32'].include?(format)
    run!(*args,'-nomount',image)
    id=engine.physical_disks.fetch(0)
    part=engine.plist(Unmounter::DISK,'list','-plist',id).fetch('AllDisksAndPartitions').fetch(0).fetch('Partitions').last.fetch('DeviceIdentifier')
    raise 'Unexpected image partition' unless part.match?(/\A#{Regexp.escape(id)}s\d+\z/)
    FileUtils.mkdir_p(mount)
    run!(Unmounter::DISK,'mount','-mountPoint',mount,part)
  else
    run!(*args,'-mountpoint',mount,image)
  end
end

# Never recursively delete a directory that may still contain a mounted volume.
def workspace(prefix)
  dir=File.realpath(Dir.mktmpdir(prefix))
  yield dir
ensure
  if dir
    image=File.join(dir,'private.dmg')
    attached=File.exist?(image) && TestImage.new(image).image_device
    if attached
      warn "Test image remains attached. Preserved fixture at #{dir}"
    else
      mount=File.join(dir,'volume')
      Dir.rmdir(mount) if File.directory?(mount)
      File.unlink(image) if File.file?(image)
      Dir.rmdir(dir)
    end
  end
end
