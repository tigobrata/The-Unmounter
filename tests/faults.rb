require_relative '../src/engine'
Status=Struct.new(:exitstatus) { def success?; exitstatus==0;end }
class Fault < Unmounter
  attr_reader :ops
  def initialize(which)
    @which=which; @ops=[]; @done=false
  end
  def selected(id, token)
    raise 'drive changed' if @done && @which==:swap
    {mounts: @done && @which!=:remount ? [] : ['/test']}
  end
  def sleep(*); end
  def holders(*); {};end
  def image_dependencies(*); []; end
  def capture(*args)
    op=args[1]; @ops<<op
    ok = case op
    when 'unmountDisk' then @done=true
    when 'eject' then @which==:retry && @ops.count('eject')==2
    end
    ['', 'device busy', Status.new(ok ? 0 : 1)]
  end
end
{swap:0,remount:0,retry:2,refusal:3}.each do |which, count|
  f=Fault.new(which)
  begin
    value=f.eject_selected('disk900','test')
    raise 'false success' unless which==:retry && value=='Safe to unplug.'
  rescue => e
    raise if which==:retry || !e.message.match?(/drive changed|mounted again|not confirmed/)
  end
  raise f.ops.inspect unless f.ops.count('eject')==count
  puts "PASS injected #{which} (#{count} normal eject commands)"
end
e=Unmounter.new
begin
  e.holders(['/nonexistent/Unmounter-TEST'])
  raise 'unreadable mount misclassified'
rescue => x
  raise unless x.message.include?('Could not inspect')
  puts 'PASS failed inspection detected'
end
f=Fault.new(:retry)
cache=File.join(Dir.home,'Library/Caches/pt.tiago.the-unmounter'); FileUtils.mkdir_p(cache)
File.open(File.join(cache,'disk900.lock'),'w') do |l|
  l.flock(File::LOCK_EX)
  begin
    f.eject('disk900','test');raise 'concurrent eject accepted'
  rescue => e
    raise unless e.message.include?('already running') && f.ops.empty?
    puts 'PASS simultaneous eject excluded before disk commands'
  end
end
