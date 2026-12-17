framework_path = 'audiotags/Frameworks/audiotags.xcframework'
unless File.directory?(File.join(__dir__, framework_path))
  raise "Missing vendored audiotags iOS framework at #{File.join(__dir__, framework_path)}. Commit the prebuilt xcframework before building."
end

Pod::Spec.new do |s|
  s.name             = 'audiotags'
  s.version          = '1.4.5'
  s.summary          = 'A newFlutter plugin project.'
  s.description      = <<-DESC
A new Flutter plugin project.
                       DESC
  s.homepage         = 'http://example.com'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Your Company' => 'email@example.com' }
  s.source           = { :path => '.' }
  s.source_files = 'Classes/**/*', 'audiotags/Sources/audiotags/*.swift', 'audiotags/Sources/AudiotagsLinker/**/*.{c,h}'
  s.dependency 'Flutter'
  s.platform = :ios, '9.0'
  s.vendored_frameworks = framework_path
  s.static_framework = true

  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version = '5.0'
end
