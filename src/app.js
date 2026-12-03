ObjC.import('AppKit')
let win, stack, status, refresh, timer, handler, resources, job, pipe, operation
let drives = [], selectedName = '', lastScan = 0, signature = null, sticky = false
function label(text, size, bold) {
  const view = $.NSTextField.labelWithString(text)
  view.font = bold ? $.NSFont.boldSystemFontOfSize(size) : $.NSFont.systemFontOfSize(size)
  view.lineBreakMode = 4
  return view
}
function button(text, selector) {
  return $.NSButton.buttonWithTitleTargetAction(text, handler, selector)
}
function place(view, x, y, w, h, parent) {
  view.frame = $.NSMakeRect(x,y,w,h)
  parent.addSubview(view)
}
let panel, driveTitle, appMenu, fileMenu, explanation, guidance, details, showFile, showApp, quitBtn, forceBtn, again, retry
let target, rows=[], lastFailure='', logDetails=false, runContext
function plain(text,x,y,w,h,size,bold) {
  const v=label(text,size,bold)
  v.lineBreakMode=0
  v.maximumNumberOfLines=0
  place(v,x,y,w,h,panel.contentView)
  return v
}
function control(text,sel,x,y,w) {
  const v=button(text,sel)
  place(v,x,y,w,32,panel.contentView)
  return v
}
function appFor(r) {
  if (!r) return null
  const app=$.NSRunningApplication.runningApplicationWithProcessIdentifier(r.pid)
  return app && !app.isNil() ? app : null
}
function displayName(r) {
  const a=appFor(r)
  return (a && ObjC.unwrap(a.localizedName)) || r.name || 'Background process'
}
function currentRow() { return rows[Number(appMenu.indexOfSelectedItem)] }
const rgb=(r,g,b)=>$.NSColor.colorWithSRGBRedGreenBlueAlpha(r/255,g/255,b/255,1)
function card(parent,x,y,w,h,fill,border) {
  const box=$.NSBox.alloc.initWithFrame($.NSMakeRect(x,y,w,h))
  box.boxType=4;box.borderType=1;box.cornerRadius=11;box.borderWidth=1
  box.fillColor=fill;box.borderColor=border; parent.addSubview(box)
}
function styleWindow(w) {
  w.appearance=$.NSAppearance.appearanceNamed('NSAppearanceNameAqua')
  w.backgroundColor=$.NSColor.whiteColor
}
function strip(parent,x,y,w,h,color) {
  const view=$.NSBox.alloc.initWithFrame($.NSMakeRect(x,y,w,h))
  view.boxType=4;view.borderType=0;view.cornerRadius=0;view.fillColor=color
  parent.addSubview(view)
}
function header(parent,w,y,h) {
  strip(parent,0,y,w,h,rgb(246,248,251))
  strip(parent,0,y-1,w,1,rgb(226,231,237))
  strip(parent,0,y-2,w,1,rgb(245,247,249))
}
function quiet(b) {
  b.bordered=false
  b.contentTintColor=rgb(51,99,157)
}
function driveArt(parent,x,y,size) {
  const v=$.NSImageView.alloc.initWithFrame($.NSMakeRect(x,y,size,size))
  v.image=$.NSImage.alloc.initWithContentsOfFile(resources+'/drive.png')
  v.imageScaling=3;parent.addSubview(v)
}
function blue(b) { b.bezelColor=rgb(40,109,202) }
function normalApp(r) {const a=appFor(r);return a && a.activationPolicy===0 ? a : null}
function parentApp(r) {
  if(!r)return null
  for(const pid of r.parents || []) {
    const a=appFor({pid:pid})
    if(a && a.activationPolicy===0) return a
  }
  return null
}
function appOwnerRow(r) {
  if(!r || !r.app_on_drive || r.app_on_drive.main)return r
  const owners=rows.filter(row=>row.app_on_drive && row.app_on_drive.main && row.app_on_drive.bundle===r.app_on_drive.bundle)
  return owners.length===1 ? owners[0] : r
}
function friendlyName(r) {
  const a=normalApp(r)
  if(a)return ObjC.unwrap(a.localizedName)
  if(r.app_on_drive)return r.app_on_drive.main ? r.app_on_drive.label : 'A helper for '+r.app_on_drive.label
  const p=parentApp(r)
  if(p)return 'A helper for '+ObjC.unwrap(p.localizedName)
  return 'A background helper'
}
function friendlyFile(p) {
  if(p.endsWith('/.DS_Store'))return 'Finder’s folder settings'
  if(p.endsWith('/.VolumeIcon.icns'))return 'The drive’s picture in Finder'
  return p.split('/').filter(Boolean).pop() || p
}
let confirmBox, pendingChoice
function clearConfirm(){
  if(confirmBox){confirmBox.removeFromSuperview;confirmBox=null}
  pendingChoice=null
}
function redrawPanel() {
  clearConfirm()
  const r=currentRow(), owner=appOwnerRow(r), a=normalApp(owner) || (owner && owner.app_on_drive && owner.app_on_drive.main ? appFor(owner) : null), p=parentApp(r)
  const canQuitApp=owner && owner.app_on_drive && owner.app_on_drive.main
  fileMenu.removeAllItems
  if(r)r.paths.forEach((v,i)=>fileMenu.addItemWithTitle((r.paths.length>1 ? (i+1)+'. ' : '')+friendlyFile(v)))
  if(!fileMenu.numberOfItems)fileMenu.addItemWithTitle('No open file to show')
  showFile.enabled=!!(r && r.paths.length)
  showApp.enabled=!!(a || p)
  showApp.title=a || p ? 'Open '+ObjC.unwrap((a || p).localizedName) : 'No app window to open'
  forceBtn.enabled=!!(r && r.controllable && !r.moving)
  quitBtn.enabled=!!(owner && owner.controllable && !owner.moving && r && !r.moving)
  quitBtn.title=canQuitApp?'Quit app and retry…':(a?'Ask app to close…':'Ask helper to stop…')
  explanation.stringValue=/^(Force Eject|Quit and retry)/.test(lastFailure) ? lastFailure : !r?(lastFailure?'The Mac hasn’t named what is keeping the drive busy.':'Nothing has a file open here right now.'):
    r.moving?'The open files changed while we checked. Something may still be copying or saving.':
    r.writable?'A file is open for changes. There may be work waiting to be saved.':
    r.app_on_drive?r.app_on_drive.label+' is running from this drive. macOS may keep the drive mounted while the app or its helpers are open.':
    r.folders?'A folder on this drive is still open. Closing its window may free the drive.':
    r.paths.length && r.paths.every(v=>v.endsWith('/.DS_Store'))?'Finder’s folder settings are open. This small file remembers things like how icons are arranged.':
    r.mapped?'Part of a file is still in use, even though its window may be closed.':
    'A file is still open. It could be part of a paused copy.'
  const helper=r && !a ? 'Helpers do small jobs for apps and often have no window of their own. ' : ''
  guidance.stringValue=!r?'Choose Try ejecting. Keep the drive plugged in until you see “Safe to unplug.”':
    r.moving?'Let the copy or save finish. Then choose Check again.':
    canQuitApp?'Save any work and stop running tasks in '+owner.app_on_drive.label+', then choose Quit app and retry.':
    helper+(a || p?'Open the app and check for a copy or unsaved work.':'Use Show in Finder to see which file or folder is involved.')
  details.stringValue=logDetails ? ((r ? (r.name || '')+'  ·  PID '+r.pid+'   '+r.program+'\n'+(r.paths[Number(fileMenu.indexOfSelectedItem)] || '')+'\n' : '')+lastFailure) : ''
}
let emptyPage, emptyTitle, emptyBody, emptyDetails, emptyToggle
function layoutInvestigator(empty) {
  if(!emptyPage) {
    emptyPage=$.NSView.alloc.initWithFrame($.NSMakeRect(0,0,668,195))
    panel.contentView.addSubview(emptyPage)
    driveArt(emptyPage,24,85,88)
    emptyTitle=label('',22,true)
    place(emptyTitle,123,123,505,32,emptyPage)
    emptyBody=label('',14,false)
    emptyBody.lineBreakMode=0;emptyBody.maximumNumberOfLines=0
    emptyBody.textColor=rgb(76,88,102)
    place(emptyBody,124,60,502,64,emptyPage)
    emptyToggle=button('Technical details','detail:')
    quiet(emptyToggle);place(emptyToggle,22,18,139,32,emptyPage)
    emptyDetails=label('',11,false)
    emptyDetails.maximumNumberOfLines=0;emptyDetails.lineBreakMode=0
    place(emptyDetails,25,50,611,45,emptyPage)
    place(button('Check again','check:'),269,18,112,32,emptyPage)
    place(button('Force Eject…','forceDrive:'),385,18,118,32,emptyPage)
    const eject=button('Try ejecting','retry:');blue(eject)
    place(eject,510,18,129,32,emptyPage)
  }
  const children=panel.contentView.subviews.copy
  for(let i=0;i<children.count;i++)children.objectAtIndex(i).hidden=empty
  emptyPage.hidden=!empty
  panel.setContentSize($.NSMakeSize(668,empty?(logDetails && lastFailure ? 250 : 195):572))
  if(empty) {
    emptyTitle.stringValue=lastFailure?'The drive is still connected':'No open files found'
    emptyBody.stringValue=/^(Force Eject|Quit and retry)/.test(lastFailure) ? lastFailure : lastFailure?'The last eject didn’t finish. Check again for an app using this drive, or retry the eject.':'No apps currently show open files on '+target.name+'. You can try ejecting it now.'
    emptyToggle.hidden=!lastFailure
    if(logDetails && lastFailure) {emptyPage.setFrameSize($.NSMakeSize(668,250));emptyTitle.setFrameOrigin($.NSMakePoint(123,181));emptyBody.setFrameOrigin($.NSMakePoint(124,118))} else {emptyPage.setFrameSize($.NSMakeSize(668,195));emptyTitle.setFrameOrigin($.NSMakePoint(123,123));emptyBody.setFrameOrigin($.NSMakePoint(124,60))}
    emptyDetails.stringValue=logDetails?lastFailure:''
  }
}
function openInvestigator(d, reason) {
  target=d;lastFailure=reason || '';logDetails=false
  if(!panel) {
    panel=$.NSWindow.alloc.initWithContentRectStyleMaskBackingDefer($.NSMakeRect(0,0,668,572),3,2,false)
    panel.title='Eject Investigator';panel.releasedWhenClosed=false;styleWindow(panel);header(panel.contentView,668,493,79)
    driveArt(panel.contentView,23,507,52)
    strip(panel.contentView,34,350,600,1,rgb(231,235,240))
    strip(panel.contentView,34,187,600,1,rgb(231,235,240))
    driveTitle=plain('',85,511,551,36,22,true)
    plain('What’s using this drive?',33,445,597,25,17,true)
    appMenu=$.NSPopUpButton.alloc.initWithFramePullsDown($.NSMakeRect(29,406,606,32),false)
    appMenu.target=handler;appMenu.action='pick:';panel.contentView.addSubview(appMenu)
    explanation=plain('',34,359,600,45,14,false)
    plain('Review the open file',33,322,596,25,17,true)
    fileMenu=$.NSPopUpButton.alloc.initWithFramePullsDown($.NSMakeRect(29,285,606,32),false)
    panel.contentView.addSubview(fileMenu)
    showFile=control('Show in Finder','showFile:',28,248,142)
    showApp=control('Open app','showApp:',172,248,250)
    guidance=plain('',34,190,595,54,14,false)
    plain('When you’ve saved your work',33,159,598,26,17,true)
    retry=control('Try ejecting','retry:',28,114,123);blue(retry)
    again=control('Check again','check:',155,114,115)
    quitBtn=control('Ask app to close…','askQuit:',274,114,175)
    forceBtn=control('Stop it anyway…','force:',453,114,163)
    control('Force Eject…','forceDrive:',493,59,135)
    quiet(control('Technical details','detail:',22,58,150))
    quiet(again)
    details=plain('',184,9,457,80,11,false)
    panel.center
  }
  driveTitle.stringValue=d.name || d.id
  rows=[];appMenu.removeAllItems;appMenu.addItemWithTitle('Checking…');redrawPanel();layoutInvestigator(true);emptyTitle.stringValue='Checking open files…';emptyBody.stringValue=d.name || d.id
  panel.makeKeyAndOrderFront(null);start('inspect',[d.id,d.token])
}
function loadRows(items) {
  rows=items.slice().sort((a,b)=>Number(!!(b.app_on_drive && b.app_on_drive.main))-Number(!!(a.app_on_drive && a.app_on_drive.main)));appMenu.removeAllItems
  if (!rows.length) appMenu.addItemWithTitle('No visible app')
  rows.forEach((r,i)=>appMenu.addItemWithTitle((rows.length>1 ? (i+1)+'. ' : '')+friendlyName(r)+'   ·   '+r.paths.length+' open location'+(r.paths.length===1?'':'s')))
  layoutInvestigator(rows.length===0);redrawPanel()
}
function inform(title,body,choice) {
  const a=$.NSAlert.alloc.init
  a.messageText=title;a.informativeText=body
  a.addButtonWithTitle(choice?'Cancel':'OK')
  if(choice) a.addButtonWithTitle(choice)
  return a.runModal===1001
}
function act(force, driveOnly) {
  const r=force ? currentRow() : appOwnerRow(currentRow())
  const quitAndEject=!force && r && r.app_on_drive && r.app_on_drive.main
  if(job || !target || (!driveOnly && (!r || !r.controllable || r.moving)))return
  clearConfirm();pendingChoice={drive:target,row:r,action:driveOnly?'force-eject':force?'force':quitAndEject?'quit-and-eject':'quit'}
  confirmBox=$.NSView.alloc.initWithFrame($.NSMakeRect(16,87,636,402))
  const compact=driveOnly && !rows.length
  if(compact) confirmBox.frame=$.NSMakeRect(0,0,668,195)
  panel.contentView.addSubview(confirmBox)
  card(confirmBox,0,0,compact?668:636,compact?195:402,rgb(255,255,255),rgb(136,174,217))
  function copy(t,x,y,w,h,size,bold) {
    const v=label(t,size,bold);v.maximumNumberOfLines=0;v.lineBreakMode=0;place(v,x,y,w,h,confirmBox)
  }
  if(driveOnly) {
    const offset=compact?0:170
    copy('Force eject '+target.name+'?',27,128+offset,580,40,22,true)
    copy('Save your work and stop any copies first. Force Eject can interrupt activity macOS can’t identify.',27,74+offset,570,48,14,false)
    place(button('Cancel','cancelChoice:'),24,24,112,34,confirmBox)
    place(button('Force Eject','applyChoice:'),148,24,135,34,confirmBox)
    return
  }
  copy(force?'Stop it now?':quitAndEject?'Quit and retry ejecting?':'Ask it to close?',27,312,580,40,25,true)
  copy(friendlyName(r),27,273,580,30,18,true)
  copy(force?'Only do this if you have saved your work and checked that nothing is copying. Stopping this task immediately can lose unsaved changes.':'Save your work first. An app may ask you to save before it closes. A helper without a window may stop immediately.',27,146,572,110,16,false)
  copy(quitAndEject?'The Unmounter retries the normal eject after the app closes.':'The drive stays plugged in. You can try ejecting again afterward.',27,95,580,45,14,false)
  const cancel=button('Keep it running','cancelChoice:');blue(cancel)
  place(cancel,24,34,170,36,confirmBox)
  place(button(force?'Stop now':quitAndEject?'Quit and retry':'Ask to close','applyChoice:'),204,34,160,36,confirmBox)
}
function pickDrive(sender) {
  if (job && operation==='list') { job.waitUntilExit; discardOutput(); job=null }
  if(job) return null
  return drives[Number(sender.tag)]
}
let outputPath, outputHandle
function discardOutput() {
  if(outputHandle) { outputHandle.closeFile; outputHandle=null }
  if(outputPath) { $.NSFileManager.defaultManager.removeItemAtPathError(outputPath,null); outputPath=null }
}
function start(op, args) {
  if (job) return
  const p = $.NSTask.alloc.init
  outputPath=ObjC.unwrap($.NSTemporaryDirectory())+'/'+ObjC.unwrap($.NSUUID.UUID.UUIDString)+'.json'
  $.NSFileManager.defaultManager.createFileAtPathContentsAttributes(outputPath,$.NSData.data,$({NSFilePosixPermissions:384}))
  outputHandle=$.NSFileHandle.fileHandleForUpdatingAtPath(outputPath)
  if(!outputHandle || outputHandle.isNil() || !$.NSFileManager.defaultManager.removeItemAtPathError(outputPath,null)) {
    discardOutput();failed('Could not create a private workspace for the disk check.');return
  }
  outputPath=null
  p.launchPath = '/usr/bin/ruby'
  p.currentDirectoryPath = '/'
  p.arguments = [resources+'/engine.rb','--parent',String($.NSProcessInfo.processInfo.processIdentifier),op].concat(args || [])
  p.standardOutput = outputHandle
  p.standardError = $.NSFileHandle.fileHandleWithNullDevice
  operation = op
  lastScan = Date.now()
  if (op === 'eject' || op === 'force-eject' || op === 'quit-and-eject') {
    status.stringValue = op === 'force-eject' ? 'Checking for writes before force eject…' : 'Ejecting '+selectedName+'…  Waiting for transfers and releasing idle apps.'
    refresh.enabled = false
    render(true)
  }
  try { p.launch; job = p } catch (e) { failed(String(e)) }
}
function failed(message) {
  status.stringValue = 'Could not finish. '+message
  status.toolTip = message
  sticky = true
  if (operation === 'eject') {
    const alert = $.NSAlert.alloc.init
    alert.messageText = 'Keep the drive connected'
    alert.informativeText = message
    alert.runModal
  }
}
function tick() {
  if (!job) {
    if ((!panel || !panel.visible) && Date.now()-lastScan > 7000) start('list')
    return
  }
  if (job.running) return
  outputHandle.seekToFileOffset(0); const data=outputHandle.readDataToEndOfFile; discardOutput()
  job = null
  let payload
  try { payload = JSON.parse(ObjC.unwrap($.NSString.alloc.initWithDataEncoding(data,4))) }
  catch (_) { payload = {error:'The macOS disk helper returned no readable result.'} }
  refresh.enabled = true
  const done=operation
  if(payload.error) {
    if(done==='force-eject') { render(false); failed(payload.error); openInvestigator(target,'Force Eject: '+payload.error); return }
    if(done==='eject') { signature=null;render(false);sticky=true;status.stringValue='Drive still connected. Open Investigate to check your files.';openInvestigator(target,payload.error); return }
    if(done==='quit-and-eject') { render(false); openInvestigator(target,'Quit and retry: '+payload.error); return }
    if(done==='inspect' || done==='action') {
      lastFailure=payload.error;loadRows([]);explanation.stringValue=payload.error
      if(done==='action') inform('Check the drive again',payload.error)
      return
    }
    drives=[];signature=null;render(false);failed(payload.error)
  } else if(done==='inspect') {
    loadRows(payload.result)
  } else if(done==='action') {
    status.stringValue='Checking what is still open…'
    start('inspect',[target.id,target.token])
  } else if(done==='list') {
    const next=JSON.stringify(payload.result)
    if(next!==signature) { drives=payload.result;signature=next;render(false) }
    if(!sticky) status.stringValue=drives.length?'Ready to eject.':'Connect an SD card or an external drive.'
  } else {
    if(done==='quit-and-eject')selectedName=target.name
    if(panel) panel.orderOut(null)
    sticky=true;status.stringValue=selectedName+' · Safe to unplug.'
    status.toolTip=status.stringValue
    signature=null;drives=[];render(false);start('list')
  }
}
function render(busy) {
  const children = stack.subviews.copy
  for (let i=0; i<children.count; i++) children.objectAtIndex(i).removeFromSuperview
  const height=Math.max(138,drives.length*138)
  stack.setFrameSize($.NSMakeSize(520,height))
  if(!drives.length) {
    card(stack,2,height-125,512,118,$.NSColor.whiteColor,rgb(222,227,234))
    driveArt(stack,16,height-110,91)
    place(label('No drives connected',18,true),117,height-68,360,27,stack)
    place(label('Connect an external drive or SD card.',13,false),118,height-91,356,22,stack)
  }
  drives.forEach(function(d,i) {
    const y=height-(i+1)*138
    card(stack,2,y+7,512,125,$.NSColor.whiteColor,rgb(222,227,234))
    driveArt(stack,11,y+20,99)
    const name=label(d.name || d.id,20,true)
    name.toolTip=d.name || d.id
    place(name,116,y+75,268,29,stack)
    const capacity=$.NSByteCountFormatter.stringFromByteCountCountStyle(d.size,0).js
    const detail=label(capacity+'  ·  '+(d.mounts.length?'Mounted':'Unmounted'),13,false)
    detail.textColor=rgb(72,86,103)
    place(detail,117,y+49,260,21,stack)
    const model=label(d.media || d.id,11,false)
    model.textColor=$.NSColor.secondaryLabelColor;model.toolTip=d.media || d.id
    place(model,117,y+29,260,18,stack)
    const eject=button('Eject','eject:');blue(eject);eject.tag=i;eject.enabled=!busy
    place(eject,389,y+68,108,33,stack)
    const inspect=button('Investigate','investigate:')
    quiet(inspect);inspect.tag=i;inspect.enabled=!busy
    place(inspect,389,y+33,108,30,stack)
  })
}
ObjC.registerSubclass({
  name:'UnmounterActions',methods:{
    'poll:':{types:['void',['id']],implementation:function(){ tick() }},
    'refresh:':{types:['void',['id']],implementation:function(){sticky=false; start('list')}},
    'investigate:':{types:['void',['id']],implementation:function(sender){const d=pickDrive(sender);if(d)openInvestigator(d,'')}},
    'pick:':{types:['void',['id']],implementation:function(){redrawPanel()}},
    'detail:':{types:['void',['id']],implementation:function(){logDetails=!logDetails;if(rows.length)redrawPanel();else layoutInvestigator(true)}},
    'check:':{types:['void',['id']],implementation:function(){start('inspect',[target.id,target.token])}},
    'retry:':{types:['void',['id']],implementation:function(){if(!job){panel.orderOut(null);selectedName=target.name;start('eject',[target.id,target.token])}}},
    'showFile:':{types:['void',['id']],implementation:function(){
      const r=currentRow();if(!r)return
      const path=r.paths[Number(fileMenu.indexOfSelectedItem)]
      if(path && $.NSFileManager.defaultManager.fileExistsAtPath(path)) $.NSWorkspace.sharedWorkspace.activateFileViewerSelectingURLs([$.NSURL.fileURLWithPath(path)])
      else inform('File moved or closed','Choose Check again to update the file list.')
    }},
    'showApp:':{types:['void',['id']],implementation:function(){
      const r=currentRow();if(!r)return
      const owner=appOwnerRow(r)
      const a=normalApp(owner) || (owner && owner.app_on_drive && owner.app_on_drive.main ? appFor(owner) : null) || parentApp(r); if(a) a.activateWithOptions(3)
    }},
    'cancelChoice:':{types:['void',['id']],implementation:function(){clearConfirm()}},
    'applyChoice:':{types:['void',['id']],implementation:function(){
      const c=pendingChoice;if(!c || job)return
      clearConfirm()
      if(c.action==='force-eject') { panel.orderOut(null);selectedName=c.drive.name;start('force-eject',[c.drive.id,c.drive.token]);return }
      const args=[c.drive.id,c.drive.token,String(c.row.pid),c.row.proof]
      if(c.action==='quit-and-eject')start('quit-and-eject',args)
      else start('action',args.concat(c.action))
    }},
    'forceDrive:':{types:['void',['id']],implementation:function(){act(true,true)}},
    'askQuit:':{types:['void',['id']],implementation:function(){act(false)}},
    'force:':{types:['void',['id']],implementation:function(){act(true)}},
    'eject:':{types:['void',['id']],implementation:function(sender){
      const d=pickDrive(sender);if(!d)return
      if(panel) panel.orderOut(null)
      target=d;selectedName=d.name || d.id
      start('eject',[d.id,d.token])
    }}
  }
})
function run() {
  if (win) { reopen(); return }
  handler = $.UnmounterActions.alloc.init
  resources = ObjC.unwrap($.NSBundle.mainBundle.resourcePath)
  win = $.NSWindow.alloc.initWithContentRectStyleMaskBackingDefer($.NSMakeRect(0,0,560,253), 7, 2, false)
  win.title = 'The Unmounter'
  win.releasedWhenClosed = false
  const content = win.contentView
  styleWindow(win);win.backgroundColor=rgb(245,247,250);win.titlebarAppearsTransparent=true
  place(label('External drives',24,true),23,202,358,37,content)
  refresh=button('Refresh','refresh:')
  quiet(refresh);place(refresh,458,205,83,30,content)
  const scroll=$.NSScrollView.alloc.initWithFrame($.NSMakeRect(20,51,522,140))
  scroll.hasVerticalScroller = true
  scroll.autohidesScrollers = true
  scroll.drawsBackground=false
  scroll.contentView.drawsBackground=false
  scroll.borderType = 0
  stack = $.NSView.alloc.initWithFrame($.NSMakeRect(0,0,486,116))
  scroll.documentView = stack
  content.addSubview(scroll)

  status = label('Looking for drives…',13,false)
  status.textColor=rgb(86,101,119);place(status,25,13,514,26,content)
  win.center
  reopen()
  timer = $.NSTimer.scheduledTimerWithTimeIntervalTargetSelectorUserInfoRepeats(0.25,handler,'poll:',null,true)
  start('list')
}
function reopen() {
  if (win) { win.makeKeyAndOrderFront(null); $.NSApp.activateIgnoringOtherApps(true) }
}
