# Cookbook Name:: woodenbits
# Recipe:: printers

require 'open3'
require 'tempfile'

kyocera_uri = 'dnssd://Kyocera%20ECOSYS%20P2235dw._ipp._tcp.local/?uuid=4509a320-0107-0054-0068-002507532cc4'
kpdl_model_ppd = '/usr/share/cups/model/Kyocera-kpdl.ppd'
cups_driverd = '/usr/lib/cups/daemon/cups-driverd'

cups_running = lambda { system('systemctl is-active --quiet cups') }

queue_matches_uri = lambda do |queue, expected_uri|
  out, _err, status = Open3.capture3('lpstat', '-v', queue)
  status.success? && out.strip == "device for #{queue}: #{expected_uri}"
end

ppd_matches_content = lambda do |queue, expected_content|
  live_ppd = "/etc/cups/ppd/#{queue}.ppd"
  ::File.exist?(live_ppd) && ::File.read(live_ppd, encoding: 'BINARY') == expected_content
end

# 1. Kyocera-kpdl: vendor KPDL PPD (600dpi default, native trays, EcoPrint, KIR,
#    and PostScript settransfer GammaCorrection for 600/1200 dpi).
directory '/usr/share/cups/model' do
  owner 'root'
  group 'root'
  mode '0755'
  recursive true
  action :create
end

cookbook_file kpdl_model_ppd do
  source 'system/usr/share-cups-model-Kyocera-kpdl.ppd'
  owner 'root'
  group 'root'
  mode '0644'
  notifies :run, 'execute[configure cups queue Kyocera-kpdl]', :immediately
end

execute 'configure cups queue Kyocera-kpdl' do
  command [
    'lpadmin', '-p', 'Kyocera-kpdl', '-E',
    '-D', 'Kyocera ECOSYS P2235dw (KPDL)',
    '-v', kyocera_uri,
    '-P', kpdl_model_ppd
  ]
  only_if do
    cups_running.call && ::File.exist?(kpdl_model_ppd) && (
      !queue_matches_uri.call('Kyocera-kpdl', kyocera_uri) ||
      !ppd_matches_content.call('Kyocera-kpdl', ::File.read(kpdl_model_ppd, encoding: 'BINARY'))
    )
  end
end

# 2. Kyocera-pwg-raster: built on the fly from Ubuntu's system pwgrast.ppd
#    (never cached in chef-repo) with PWG Raster, monochrome, sRGB, Letter,
#    duplex, and manual-copies fixes applied.
build_pwg_raster_ppd = lambda do
  raw, _err, status = Open3.capture3(cups_driverd, 'cat', 'drv:///cupsfilters.drv/pwgrast.ppd', binmode: true)
  raise 'Failed to extract drv:///cupsfilters.drv/pwgrast.ppd via cups-driverd' unless status.success? && !raw.empty?

  updated = raw.b
  updated.sub!(/^\*cupsFilter2:\s*"application\/vnd\.cups-raster image\/pwg-raster 0 -"$/,
               '*cupsFilter2: "image/pwg-raster image/pwg-raster 0 -"')
  updated.sub!(/^\*ColorDevice:\s*True\b/i, '*ColorDevice: False')
  updated.sub!(/^\*DefaultPwgRasterDocumentType:.*$/, '*DefaultPwgRasterDocumentType: SRgb_8')
  updated.sub!(/^\*DefaultOptionDuplex:.*$/, '*DefaultOptionDuplex: True')
  updated.sub!(/^\*DefaultPageSize:.*$/, '*DefaultPageSize: Letter')
  updated.sub!(/^\*DefaultPageRegion:.*$/, '*DefaultPageRegion: Letter')
  updated.sub!(/^\*DefaultImageableArea:.*$/, '*DefaultImageableArea: Letter')
  updated.sub!(/^\*DefaultPaperDimension:.*$/, '*DefaultPaperDimension: Letter')
  updated.sub!(/^\*DefaultResolution:.*$/, '*DefaultResolution: 600dpi')
  unless updated.match?(/^\*cupsManualCopies:/i)
    updated.sub!(/^(\*cupsVersion:.*)$/, "\\1\n*cupsManualCopies: True")
  end
  updated
end

ruby_block 'configure cups queue Kyocera-pwg-raster' do
  block do
    ppd_content = build_pwg_raster_ppd.call
    Tempfile.create(['Kyocera-pwg-raster', '.ppd']) do |tmp|
      tmp.binmode
      tmp.write(ppd_content)
      tmp.flush
      unless system(
        'lpadmin', '-p', 'Kyocera-pwg-raster', '-E',
        '-D', 'Kyocera ECOSYS P2235dw (PWG Raster)',
        '-v', kyocera_uri,
        '-P', tmp.path
      )
        raise 'lpadmin failed to configure Kyocera-pwg-raster'
      end
    end
  end
  only_if do
    cups_running.call &&
      ::File.executable?(cups_driverd) && (
        !queue_matches_uri.call('Kyocera-pwg-raster', kyocera_uri) ||
        !ppd_matches_content.call('Kyocera-pwg-raster', build_pwg_raster_ppd.call)
      )
  end
end

# 3. Default workstation printer.
execute 'set default cups printer to Kyocera-kpdl' do
  command ['lpadmin', '-d', 'Kyocera-kpdl']
  only_if { cups_running.call }
  not_if do
    out, _err, status = Open3.capture3('lpstat', '-d')
    status.success? && out.strip == 'system default destination: Kyocera-kpdl'
  end
end
