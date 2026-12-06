// Claudeランチャー by Urushihara v1.1 — 画面（JXA / Cocoa）。AI は入っていません。
ObjC.import('Cocoa');

var TITLE = 'Claudeランチャー by Urushihara v1.1';
var keep = []; // GC 防止

function shq(s) { return "'" + String(s).replace(/'/g, "'\\''") + "'"; }

function appNameFromZip(p) {
  var b = p.split('/').pop().replace(/\.zip$/i, '');
  b = b.replace(/ ?\(\d+\)$/, '').replace(/-(main|master)$/, '').replace(/[\/:]/g, '_').replace(/^\.+/, '');
  return b || 'app';
}

function launch(res, zip) {
  var sa = Application.currentApplication();
  sa.includeStandardAdditions = true;
  sa.doShellScript('/bin/bash ' + shq(res + '/launch.sh') + ' ' + shq(zip));
}

function fallbackUI(res, err) {
  // Cocoa 画面が作れなかった時の予備（ダイアログ式）
  var sa = Application.currentApplication();
  sa.includeStandardAdditions = true;
  var f = sa.chooseFile({ withPrompt: '組み立てるアプリの zip を選んでください', ofType: ['public.zip-archive'] });
  var zip = f.toString();
  sa.displayDialog('「' + zip.split('/').pop() + '」を組み立てます。\n作業フォルダ: ~/BuildWork/' + appNameFromZip(zip),
    { withTitle: TITLE, buttons: ['キャンセル', '組み立て開始'], defaultButton: '組み立て開始', cancelButton: 'キャンセル' });
  launch(res, zip);
}

function run(argv) {
  var res = argv[0];
  try {
    mainUI(res);
  } catch (e) {
    try { fallbackUI(res, e); } catch (e2) { /* キャンセル */ }
  }
}

function mainUI(res) {
  var app = $.NSApplication.sharedApplication;
  app.setActivationPolicy(0); // Regular
  var icon = $.NSImage.alloc.initWithContentsOfFile(res + '/AppIcon.icns');
  if (icon) app.applicationIconImage = icon;

  var state = { zip: null };
  var ui = {};

  function isZip(p) { return p && /\.zip$/i.test(p); }

  function setZip(p) {
    state.zip = p;
    ui.file.stringValue = '📦 ' + p.split('/').pop();
    ui.file.textColor = $.NSColor.labelColor;
    ui.status.stringValue = '作業フォルダ: ~/BuildWork/' + appNameFromZip(p) + '\n「組み立て開始」を押してください。';
    ui.start.enabled = true;
  }

  function alert(msg) {
    var a = $.NSAlert.alloc.init;
    a.messageText = TITLE;
    a.informativeText = msg;
    a.runModal;
  }

  function dropPath(sender) {
    var pb = sender.draggingPasteboard;
    var arr = ObjC.deepUnwrap(pb.propertyListForType('NSFilenamesPboardType'));
    if (arr && arr.length) return String(arr[0]);
    var urls = pb.readObjectsForClassesOptions($.NSArray.arrayWithObject($.NSURL), $.NSDictionary.dictionary);
    if (urls && urls.count > 0) return urls.objectAtIndex(0).path.js;
    return null;
  }

  function highlight(on) {
    ui.box.borderColor = on ? $.NSColor.systemBlueColor : $.NSColor.tertiaryLabelColor;
    ui.box.fillColor = on ? $.NSColor.systemBlueColor.colorWithAlphaComponent(0.12) : $.NSColor.clearColor;
  }

  ObjC.registerSubclass({
    name: 'CLDropView',
    superclass: 'NSView',
    methods: {
      'draggingEntered:': { types: ['unsigned long', ['id']], implementation: function (s) {
        var p = dropPath(s); if (isZip(p)) { highlight(true); return 1; } return 0; } },
      'draggingUpdated:': { types: ['unsigned long', ['id']], implementation: function (s) {
        return isZip(dropPath(s)) ? 1 : 0; } },
      'draggingExited:': { types: ['void', ['id']], implementation: function (s) { highlight(false); } },
      'prepareForDragOperation:': { types: ['bool', ['id']], implementation: function (s) { return true; } },
      'performDragOperation:': { types: ['bool', ['id']], implementation: function (s) {
        highlight(false);
        var p = dropPath(s);
        if (!isZip(p)) return false;
        setZip(p); return true; } }
    }
  });

  ObjC.registerSubclass({
    name: 'CLController',
    superclass: 'NSObject',
    methods: {
      'chooseZip:': { types: ['void', ['id']], implementation: function (sender) {
        var panel = $.NSOpenPanel.openPanel;
        panel.canChooseFiles = true;
        panel.canChooseDirectories = false;
        panel.allowsMultipleSelection = false;
        panel.allowedFileTypes = $(['zip']);
        panel.message = '組み立てるアプリの zip を選んでください';
        if (panel.runModal == 1) setZip(panel.URL.path.js);
      } },
      'startBuild:': { types: ['void', ['id']], implementation: function (sender) {
        if (!state.zip) { alert('先に zip を選ぶか、ドラッグ＆ドロップしてください。'); return; }
        try {
          launch(res, state.zip);
          ui.status.stringValue = 'ターミナルで組み立てを始めました（~/BuildWork/' + appNameFromZip(state.zip) + '）。\n許可を求められた時だけ答えてください。';
        } catch (e) {
          alert('ターミナルを開けませんでした。\n\n' + e);
        }
      } },
      'windowWillClose:': { types: ['void', ['id']], implementation: function (n) { $.NSApplication.sharedApplication.terminate(null); } }
    }
  });

  var ctl = $.CLController.alloc.init;
  keep.push(ctl);

  // メニュー（⌘Q で終了）
  var menubar = $.NSMenu.alloc.init;
  var appItem = $.NSMenuItem.alloc.init;
  menubar.addItem(appItem);
  var appMenu = $.NSMenu.alloc.init;
  appMenu.addItem($.NSMenuItem.alloc.initWithTitleActionKeyEquivalent('Claudeランチャーを終了', 'terminate:', 'q'));
  appItem.submenu = appMenu;
  app.mainMenu = menubar;
  keep.push(menubar, appItem, appMenu);

  var W = 520, H = 450;
  var win = $.NSWindow.alloc.initWithContentRectStyleMaskBackingDefer($.NSMakeRect(0, 0, W, H), 1 | 2 | 4, 2, false);
  win.title = TITLE;
  win.releasedWhenClosed = false;
  win.delegate = ctl;

  var view = $.CLDropView.alloc.initWithFrame($.NSMakeRect(0, 0, W, H));
  view.registerForDraggedTypes($(['NSFilenamesPboardType', 'public.file-url']));
  win.contentView = view;

  function label(text, x, y, w, h, font, color) {
    var l = $.NSTextField.labelWithString(text);
    l.frame = $.NSMakeRect(x, y, w, h);
    l.alignment = 2; // center
    if (font) l.font = font;
    if (color) l.textColor = color;
    view.addSubview(l);
    return l;
  }

  label('Claudeランチャー', 20, 392, W - 40, 34, $.NSFont.boldSystemFontOfSize(26));
  label('by Urushihara  v1.1', 20, 370, W - 40, 20, $.NSFont.systemFontOfSize(12), $.NSColor.secondaryLabelColor);

  var box = $.NSBox.alloc.initWithFrame($.NSMakeRect(30, 180, W - 60, 175));
  box.boxType = 4; // custom
  box.titlePosition = 0; // no title
  box.borderWidth = 2;
  box.cornerRadius = 12;
  box.borderColor = $.NSColor.tertiaryLabelColor;
  box.fillColor = $.NSColor.clearColor;
  view.addSubview(box);
  ui.box = box;

  label('ここにアプリの zip をドラッグ＆ドロップ', 40, 300, W - 80, 24, $.NSFont.systemFontOfSize(16));
  ui.file = label('（まだ zip が選ばれていません）', 40, 262, W - 80, 24, $.NSFont.boldSystemFontOfSize(14), $.NSColor.secondaryLabelColor);
  ui.file.lineBreakMode = 5; // truncate middle

  var choose = $.NSButton.alloc.initWithFrame($.NSMakeRect((W - 170) / 2, 200, 170, 34));
  choose.title = 'zip を選ぶ…';
  choose.bezelStyle = 1;
  choose.target = ctl;
  choose.action = 'chooseZip:';
  view.addSubview(choose);

  var start = $.NSButton.alloc.initWithFrame($.NSMakeRect(30, 88, W - 60, 72));
  start.title = '組み立て開始';
  start.bezelStyle = 2; // 大きい四角ボタン
  start.font = $.NSFont.boldSystemFontOfSize(26);
  start.target = ctl;
  start.action = 'startBuild:';
  start.enabled = false;
  view.addSubview(start);
  ui.start = start;

  ui.status = label('作業フォルダ: ~/BuildWork/<アプリ名>', 30, 22, W - 60, 48, $.NSFont.systemFontOfSize(12), $.NSColor.secondaryLabelColor);
  ui.status.maximumNumberOfLines = 3;

  keep.push(win, view, box, choose, start);

  win.center;
  win.makeKeyAndOrderFront(null);
  app.activateIgnoringOtherApps(true);
  app.run;
}
