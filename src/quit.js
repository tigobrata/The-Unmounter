ObjC.import('AppKit')
function run(args) {
  const app = $.NSRunningApplication.runningApplicationWithProcessIdentifier(Number(args[0]))
  if (!app || app.isNil()) return 'background'
  const bundle = ObjC.unwrap(app.bundleIdentifier) || ''
  if (app.activationPolicy === 0 || bundle === 'com.apple.finder' || (args[1] === 'reviewed-app' && !!bundle)) {
    if (!app.terminate) return 'declined'
    return 'requested'
  }
  return bundle ? 'service' : 'background'
}
