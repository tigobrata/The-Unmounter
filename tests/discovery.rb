require_relative '../src/engine'
class Fixture < Unmounter
  def physical_disks
    %w[disk0 disk1 disk2 disk3 disk4]
  end
  def media_entries
    physical_disks.map { |d| [d, {'IORegistryEntryID'=>d,'Removable'=>d=='disk1','Ejectable'=>d=='disk1'}] }.to_h
  end
  def plist(*args)
    return {'DeviceIdentifier'=>'disk9s1','APFSPhysicalStores'=>[{'APFSPhysicalStore'=>'disk0s1'}]} if args[1]=='info'
    { 'AllDisksAndPartitions' => physical_disks.map { |d| {'DeviceIdentifier'=>d,'OSInternal'=> %w[disk0 disk1 disk3].include?(d),'Partitions'=>[{'DeviceIdentifier'=>d+'s1','MountPoint'=>'/Volumes/'+d}]} }+[
      {'DeviceIdentifier'=>'disk9','APFSPhysicalStores'=>[{'DeviceIdentifier'=>'disk0s1'}],'APFSVolumes'=>[{'MountPoint'=>'/'}]},
      {'DeviceIdentifier'=>'disk10','APFSPhysicalStores'=>[{'DeviceIdentifier'=>'disk4s1'},{'DeviceIdentifier'=>'disk3s1'}]}
    ]}
  end
end
ids=Fixture.new.inventory.map { |v| v[:id] }
abort ids.inspect unless ids == %w[disk1 disk2]
puts 'PASS discovery fixtures: built-in removable SD and external USB included. Startup, internal fixed disk, and shared APFS store excluded.'
