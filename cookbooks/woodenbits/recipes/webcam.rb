# Cookbook Name:: woodenbits
# Recipe:: webcam
#
# Logitech C920 webcam profile, applied automatically. The camera forgets its
# settings (zoom, focus, etc.) whenever it loses power, so a udev rule starts
# webcam-profile-load.service each time the camera connects, which applies
# /etc/webcam/logitech-c920.gpfl. ~/shed/webcam-profile-adjust (deployed by
# woodenbits::user-config) opens the guvcview control panel for live tweaks.

# webcam adjustments UI
package 'guvcview'
# webcam profile loader
package 'uvcdynctrl'

directory '/etc/webcam' do
  owner 'root'
  group 'root'
  mode '0755'
end

cookbook_file '/etc/webcam/logitech-c920.gpfl' do
  source 'system/etc/webcam-logitech-c920.gpfl'
  owner 'root'
  group 'root'
  mode '0644'
  notifies :run, 'execute[reload udev for webcam-profile]', :delayed
end

template '/usr/local/bin/webcam-profile-load' do
  source 'system/usr/local/bin/webcam-profile-load.erb'
  owner 'root'
  group 'root'
  mode '0755'
  notifies :run, 'execute[reload udev for webcam-profile]', :delayed
end

execute 'reload systemd for webcam-profile-load' do
  command 'systemctl daemon-reload'
  action :nothing
end

template '/etc/systemd/system/webcam-profile-load.service' do
  source 'system/etc/systemd/system/webcam-profile-load.service.erb'
  owner 'root'
  group 'root'
  mode '0644'
  notifies :run, 'execute[reload systemd for webcam-profile-load]', :immediately
  notifies :run, 'execute[reload udev for webcam-profile]', :delayed
end

# Re-announce existing video devices so a connected camera gets the current
# profile, loader and rule now. Does nothing when the camera is unplugged.
execute 'reload udev for webcam-profile' do
  command %Q(
    udevadm control --reload-rules
    udevadm trigger --subsystem-match=video4linux --action=add
  )
  action :nothing
end

template '/etc/udev/rules.d/99-webcam-profile.rules' do
  source 'system/etc/udev/rules.d/99-webcam-profile.rules.erb'
  owner 'root'
  group 'root'
  mode '0644'
  notifies :run, 'execute[reload udev for webcam-profile]', :delayed
end
