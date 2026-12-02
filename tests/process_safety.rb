require_relative '../src/engine'
engine=Unmounter.new
pid=spawn('/bin/sleep','180')
begin
  identity=engine.identity(pid)
  holder={uid:Process.uid,handles:[{fd:'cwd',type:'DIR'}],busy:false}
  attempts=Hash.new(0)
  5.times { engine.release(pid,holder,identity,attempts) }
  raise 'Unrelated process was signalled' unless Process.kill(0,pid) && attempts.empty?
  puts 'PASS directory-only process survives automatic escalation'
ensure
  Process.kill('TERM',pid) rescue nil
  Process.waitpid(pid)
end
begin
  Unmounter.new(-1).selected('disk0','invalid')
  raise 'Lost parent ignored'
rescue RuntimeError => e
  raise unless e.message.include?('app closed')
  puts 'PASS closed launcher cancels before drive discovery'
end
