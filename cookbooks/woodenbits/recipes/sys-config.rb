# Cookbook Name:: woodenbits
# Recipe:: sys-config

directory '/vaults' do
  mode '0755'
  action :create
end

#execute "turn off chef-client verbose logging" do
#  command "echo 'verbose_logging false' >> /etc/cinc/client.rb"
#  not_if "grep 'verbose_logging false' /etc/cinc/client.rb"
#end


if node['woodenbits']['hardware']['expresscard_sata']
  template "/etc/network/if-up.d/wifi-powerman-off" do
    source "system/etc/network-if-up.d-wifi-powerman-off.erb"
    mode 0755
  end

  template "/etc/modprobe.d/wlan.conf" do
    source "system/etc/modprobe.d-wlan.conf.erb"
    mode 0644
  end

  execute "enable ExpressCard SATA adapter" do
    command 'echo "acpiphp" >> /etc/modules'
    not_if %q(grep -e '^acpiphp' /etc/modules)
  end
end

template "/usr/local/bin/resize.rb" do
  source 'system/usr/local/bin/resize.rb.erb'
  mode '0755'
  owner 'root'
  group 'root'
end

template "/usr/local/bin/tmuxstart" do
  source 'system/usr/local/bin/tmuxstart.erb'
  mode '0755'
  owner 'root'
  group 'root'
end

execute "reload systemd" do
  command %Q(
    systemctl daemon-reload
    systemctl enable gnome-shell-suspend
    systemctl enable gnome-shell-resume
  )
  action :nothing
end

execute "reload udev" do
  command %Q(
    udevadm control --reload-rules
    udevadm trigger
  )
  action :nothing
end

%w(suspend resume).each do |name|
  template "/etc/systemd/system/gnome-shell-#{name}.service" do
    source "system/etc/systemd/system/gnome-shell-#{name}.service.erb"
    mode 0644
    owner 'root'
    group 'root'

    notifies :run, 'execute[reload systemd]', :delayed
  end

end

template "/etc/udev/rules.d/58-kinesis.rules" do
  source "system/etc/udev/rules.d/58-kinesis.rules.erb"
  mode 0644
  owner 'root'
  group 'root'

  notifies :run, 'execute[reload udev]', :delayed
end

template "/etc/udev/rules.d/59-vial.rules" do
  source "system/etc/udev/rules.d/59-vial.rules.erb"
  mode 0644
  owner 'root'
  group 'root'

  notifies :run, 'execute[reload udev]', :delayed
end

# Force Mutter's primary compositor GPU to the iGPU so gnome-shell never pins the dGPU's
# VRAM, letting the dGPU RTD3-suspend on its own (see catnap-engine). Takes effect for the
# GNOME session started after this rule is in place (log out / reboot).
template "/etc/udev/rules.d/61-mutter-primary-gpu.rules" do
  source "system/etc/udev/rules.d/61-mutter-primary-gpu.rules.erb"
  mode 0644
  owner 'root'
  group 'root'

  notifies :run, 'execute[reload udev]', :delayed
end





if node['woodenbits']['profile'] == 'personal'
  directory '/etc/pgl' do
    mode '0755'
    action :create
  end

  %w(pglcmd.conf blocklists.list allow.p2p).each do |fname|
    template "/etc/pgl/#{fname}" do
      source "system/etc/pgl/#{fname}.erb"
      mode 0644
      owner 'root'
      group 'root'
    end
  end


  template "/etc/sysctl.d/60-local.conf" do
    source "system/etc/sysctl.d-60-local.conf.erb"
    mode 0644
  end

  directory '/etc/auto.master.d' do
    mode '0755'
    action :create
  end

  #template "/etc/auto.cifs" do
  #  source "system/etc/auto.cifs.erb"
  #  mode 0755
  #end

  #template "/etc/auto.master.d/cifs.autofs" do
  #  source "system/etc/cifs.autofs.erb"
  #  mode 0644
  #end

  #template "/etc/auto.master.d/smb.autofs" do
  #  source "system/etc/smb.autofs.erb"
  #  mode 0644
  #end

  template "/etc/auto.master.d/net.autofs" do
    source "system/etc/net.autofs.erb"
    mode 0644
  end
end

template "/etc/mpd.conf" do
  source "system/etc/mpd.conf.erb"
  mode 0644
  # avoid installing config before package to avoid conflicts
  only_if { ::File.exist?("/usr/bin/mpd") }
end

directory '/etc/ncmpc' do
  mode '0755'
  action :create
end

template "/etc/ncmpc/config" do
  source "system/etc/ncmpc-config.erb"
  mode 0644
end

%w(vims vimt manage-gnome-shell cpu-epp-set).each do |script|
  template "/usr/local/bin/#{script}" do
    source "system/usr/local/bin/#{script}.erb"
    mode '0755'
  end
end

# Register a handler for gvim:///path/to/file:LINE URLs so the OS can open
# them in GVim via vimt. Rebuild the desktop database when the entry changes.
execute 'update-desktop-database' do
  command 'update-desktop-database /usr/share/applications'
  action :nothing
end

template '/usr/share/applications/gvim-url-handler.desktop' do
  source 'system/usr/share/applications/gvim-url-handler.desktop.erb'
  mode '0644'
  owner 'root'
  group 'root'
  notifies :run, 'execute[update-desktop-database]', :immediately
end

# Delete the old unmanaged setup script
file '/usr/local/bin/nvidia-app-custom-setup-on-boot' do
  action :delete
end

# Deploy the new Nvidia clock tuning scripts
%w(nvidia-minmax-clocks nvidia-min-clocks nvidia-reset-clocks).each do |script|
  template "/usr/local/bin/#{script}" do
    source "system/usr/local/bin/#{script}.erb"
    mode '0755'
    owner 'root'
    group 'root'
  end
end

execute 'nvidia systemd-daemon-reload' do
  command 'systemctl daemon-reload'
  action :nothing
end

template '/etc/systemd/system/nvidia-minmax-clocks.service' do
  source 'system/etc/systemd/system/nvidia-minmax-clocks.service.erb'
  mode '0644'
  owner 'root'
  group 'root'
  notifies :run, 'execute[nvidia systemd-daemon-reload]', :immediately
end

service 'nvidia-minmax-clocks' do
  action [:enable, :start]
end

sudo_username = ENV.fetch('SUDO_USER')

template "/usr/share/polkit-1/actions/cpu.epp.set.policy" do
  source 'system/usr/share-polkit-1-actions-cpu.epp.set.policy.erb'
  owner 'root'
  group 'root'
  mode '0644'
end

file "/etc/polkit-1/rules.d/10-cpu-epp.rules" do
  action :delete
end

file "/home/#{sudo_username}/bin/cpu-epp-set" do
  action :delete
end

# Fix two quirks in older driverless Kyocera ECOSYS PPDs (cups-filters 1.28)
# that emit image/pwg-raster:
#   1. Kyocera printers ignore NumCopies inside PWG Raster headers, printing
#      only 1 copy unless CUPS duplicates pages in software (*cupsManualCopies).
#   2. Monochrome models were erroneously marked *ColorDevice: True despite
#      only supporting Gray/Monochrome ColorModel, cluttering print dialogs.
# Native-PDF PPDs (which have no image/pwg-raster filter) are left untouched.
service 'cups' do
  action :nothing
end

patch_kyocera_pwg_ppd = lambda do |content|
  return content unless content.match?(/Kyocera|ECOSYS/i) && content.include?('image/pwg-raster')

  updated = content.dup
  unless updated.match?(/^\*cupsManualCopies:/i)
    inserted = updated.sub(/^(\*cupsVersion:.*)$/, "\\1\n*cupsManualCopies: True")
    updated = inserted == updated ? "*cupsManualCopies: True\n#{updated}" : inserted
  end
  if updated.match?(/^\*ColorDevice:\s*True\b/i) && !updated.match?(/^\*ColorModel\s+(?:RGB|CMYK|Color)/i)
    updated = updated.sub(/^(\*ColorDevice:\s*)True\b/i, '\1False')
  end
  updated
end

ruby_block 'fix Kyocera PWG Raster PPDs' do
  block do
    Dir.glob('/etc/cups/ppd/*.ppd').each do |ppd|
      content = ::File.read(ppd, encoding: 'BINARY')
      updated = patch_kyocera_pwg_ppd.call(content)
      next if updated == content

      ::File.write("/tmp/#{::File.basename(ppd)}.bak", content, mode: 'wb')
      ::File.write(ppd, updated, mode: 'wb')
    end
  end
  only_if do
    Dir.glob('/etc/cups/ppd/*.ppd').any? do |ppd|
      content = ::File.read(ppd, encoding: 'BINARY')
      patch_kyocera_pwg_ppd.call(content) != content
    end
  end
  notifies :restart, 'service[cups]', :delayed
end

