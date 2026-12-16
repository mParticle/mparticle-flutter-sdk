#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
# Run `pod lib lint mparticle_flutter_sdk.podspec` to validate before publishing.
#
Pod::Spec.new do |s|
  s.name             = 'mparticle_flutter_sdk'
  s.version          = '0.0.1'
  s.summary          = 'mParticle Flutter Wrapper'
  s.description      = <<-DESC
mParticle Flutter Wrapper
                       DESC
  s.homepage         = 'http://example.com'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Your Company' => 'email@example.com' }
  s.source           = { :path => '.' }
  s.source_files = 'mparticle_flutter_sdk/Sources/mparticle_flutter_sdk/**/*.swift'
  s.dependency 'Flutter'
  # The Swift package manifest holds the core SDK's major version; read it so the two cannot drift.
  manifest = File.read(File.join(__dir__, 'mparticle_flutter_sdk', 'Package.swift'))
  core_version = manifest[/mparticle-apple-sdk",\s*\.upToNextMajor\(from: "([^"]+)"\)/, 1] or
    raise 'mparticle_flutter_sdk.podspec: mparticle-apple-sdk version not found in Package.swift'
  # CocoaPods trunk is read-only: 9.7.6 is the newest mParticle SDK published there, so it is the CocoaPods
  # minimum. Later versions ship only as the Swift package above. The umbrella pod pulls its transitive pods.
  cocoapods_floor = '9.7.6'
  if cocoapods_floor.to_i != core_version.to_i
    raise "mparticle_flutter_sdk.podspec: the CocoaPods minimum #{cocoapods_floor} and Package.swift's " \
          "#{core_version} are different major versions; update cocoapods_floor with Package.swift"
  end
  s.dependency 'mParticle-Apple-SDK', ">= #{cocoapods_floor}", "< #{core_version.to_i + 1}.0"
  s.platform = :ios, '15.0'

  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version = '5.0'
end
