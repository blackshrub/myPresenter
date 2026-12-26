// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'strings.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class SEn extends S {
  SEn([String locale = 'en']) : super(locale);

  @override
  String get cueReturnStep => 'Return to';

  @override
  String get cuePlayVideo => 'Start video';

  @override
  String get cueRestoreStep => 'Show again';

  @override
  String get cueRestoreMusic => 'Music continues';

  @override
  String get cueMusicAgain => 'Music starts again';

  @override
  String get runIfSkip => 'Estimated end if skipped';

  @override
  String get runSimulate => 'What if we skip a video?';

  @override
  String get runSimulateOnly => 'Estimate only. The rundown stays the same.';

  @override
  String get runWaitEstimate => 'Add the missing durations to estimate the end.';

  @override
  String get signalPath => 'Signal path';

  @override
  String get signalCapture => 'Preview OBS Program';

  @override
  String get signalNoPreview => 'No preview. Check Program in OBS.';

  @override
  String get signalLastPicture => 'OBS Program snapshot';

  @override
  String get signalStale => 'Waiting for a current reading. Check the mixer connection.';

  @override
  String get signalSender => 'NDI sent';

  @override
  String get signalSenderWait => 'Waiting for an NDI frame';

  @override
  String get signalSlow => 'NDI is behind. Check the booth load.';

  @override
  String get signalReceiver => 'Receiver detected';

  @override
  String get signalReceiverWait => 'No receiver detected. Check the source on the mixer.';

  @override
  String get signalSelect => 'Check the input name and booth computer.';

  @override
  String get signalUnknown => 'Check the source in Program.';

  @override
  String get signalHidden => 'Source hidden. Check the scene and parent groups.';

  @override
  String get signalInvisible => 'Check source opacity, scale and crop.';

  @override
  String get signalCamera => 'Another source is on Program. Check the scene if you expect slides.';

  @override
  String get signalInProgram => 'Source in Program. Check the final picture.';

  @override
  String get signalAlpha => 'A transparent preset needs alpha.';

  @override
  String get signalMuted => 'Input muted';

  @override
  String get signalAudio => 'Input meter active';

  @override
  String get signalAudioGap => 'Audio interrupted at the sender';

  @override
  String get signalAudioUnknown => 'Check audio at the destination';

  @override
  String get signalChecked => 'Last reading';

  @override
  String get signalStalled => 'No recent NDI send. Check the output.';

  @override
  String get signalTest => 'Test NDI in Preview';

  @override
  String get signalTestHint => 'Two numbered frames replace the picture in OBS Preview for up to two seconds.';

  @override
  String get signalVerified => 'Both frames reached the OBS input';

  @override
  String get signalFailed => 'No match. Keep the input in OBS Preview and check the receiver.';

  @override
  String get signalTesting => 'Checking both frames…';

  @override
  String get moveStart => 'Restore or move from another computer';

  @override
  String get moveTitle => 'Move to a new computer';

  @override
  String get moveRestore => 'Restore this booth';

  @override
  String get moveRoutine => 'Routine cloud backup';

  @override
  String get moveBasic => 'All text and settings, plus media for the selected service';

  @override
  String get moveFull => 'Full transfer';

  @override
  String get moveFullInfo =>
      'Includes the entire media library. Stop editing on the old computer until the transfer finishes.';

  @override
  String get moveLan => 'Direct transfer over LAN';

  @override
  String get moveLanInfo => 'Both computers on the same network';

  @override
  String get moveCloud => 'Cloud for 6 hours';

  @override
  String get moveCloudInfo => 'One copy, valid for 6 hours after upload';

  @override
  String get moveLocal => 'Local folder or external drive';

  @override
  String get moveLocalInfo => 'Copy without an internet connection';

  @override
  String get moveText => 'Restore text and settings only';

  @override
  String get moveTextHint => 'Use the latest text backup if the service media is unavailable or out of date.';

  @override
  String get moveScope =>
      'The backup includes lyrics, liturgy, rundowns and settings. It copies media only for the selected service. Keep a separate copy of the other media.';

  @override
  String get moveReceiveLan =>
      'On the old computer, open Settings, then Import and backups. Select Move to a new computer and start a LAN transfer. Enter the address and code shown there.';

  @override
  String get moveReceiveCloud =>
      'Enter the recovery code from the old computer. If you lost it, ask the administrator.';

  @override
  String get moveSendLan =>
      'Start the transfer here. On the new computer, select Direct transfer over LAN during setup. Keep both computers on.';

  @override
  String get moveSendCloud =>
      'On the new computer, select Cloud for 6 hours during setup. Enter the recovery code. Finish the download within 6 hours of the upload. Use LAN or an external drive for large libraries on slow connections.';

  @override
  String get moveFolderOut =>
      'Select a folder with enough free space. Keep the myPresenter-transfer folder and its contents together.';

  @override
  String get moveFolderIn => 'Select the folder that contains myPresenter-transfer on your drive.';

  @override
  String get moveReview =>
      'Library restored. Check displays, NDI and audio before you save. Outputs stay off until then.';

  @override
  String get moveConfirm =>
      'After verification, this computer takes over cloud backup. The old computer keeps its local files.';

  @override
  String get moveCode => 'Recovery code';

  @override
  String get moveAddress => 'LAN address and code';

  @override
  String get moveBooth => 'Booth ID';

  @override
  String get moveMachine => 'Machine ID';

  @override
  String get moveDetails => 'Backup settings and recovery code';

  @override
  String get moveActive => 'Media to back up';

  @override
  String get moveAuto => 'Automatic · Next service';

  @override
  String get moveSync => 'Cloud backup';

  @override
  String get moveSyncNow => 'Sync now';

  @override
  String get moveSaved => 'Service media saved';

  @override
  String get moveSavedText => 'Text and settings saved';

  @override
  String get moveExpires => 'Full copy available until';

  @override
  String get movePreparing => 'Preparing files';

  @override
  String get moveUpload => 'Uploading';

  @override
  String get moveSend => 'Sending files';

  @override
  String get moveCopy => 'Copying files';

  @override
  String get moveDownload => 'Receiving files';

  @override
  String get moveVerify => 'Verifying the copy';

  @override
  String get moveRetrying => 'Reconnecting automatically';

  @override
  String get moveCloudFull => 'Insufficient cloud storage. Use LAN or an external drive.';

  @override
  String get moveDiskFull => 'Free space on the destination drive. Try again to resume the transfer.';

  @override
  String get moveReady => 'Files verified. Restart to check the outputs on this computer.';

  @override
  String get moveInstalled => 'Restart myPresenter';

  @override
  String get moveBroadcast =>
      'Media transfer paused during Live or while the broadcast connection is active or unavailable.';

  @override
  String get movePaused => 'Sync paused';

  @override
  String get moveResume => 'Resume sync';

  @override
  String get movePair => 'Enter this address and code on the new computer within 15 minutes.';

  @override
  String get moveDone => 'Transfer complete';

  @override
  String get moveSynced => 'Up to date';

  @override
  String get moveEmpty => 'No upcoming service. Select a service to include its media.';

  @override
  String get moveCancelled => 'Transfer cancelled';

  @override
  String get moveBadCode => 'Check the recovery code. It may have changed after a transfer.';

  @override
  String get moveBadPair => 'Check the address and code on the old computer.';

  @override
  String get moveUnavailable => 'This copy is unavailable or has expired.';

  @override
  String get moveUnconfigured => 'Cloud backup is not configured on this computer. LAN and local copies are available.';

  @override
  String get moveDenied =>
      'This computer cannot sync this booth. Check the booth registration with your administrator.';

  @override
  String get moveMissing => 'Some media files are missing. Check the source files on this computer.';

  @override
  String get moveSyncError => 'Check the connection and free space. Then select Sync now.';

  @override
  String get moveError => 'Transfer incomplete. Check the connection and free space. Try again to resume.';

  @override
  String get moveNetwork => 'Connect both computers to the same LAN and try again.';

  @override
  String get moveOccupied => 'This folder already contains a transfer. Select a different folder.';

  @override
  String get moveFolderError => 'Select an existing folder.';

  @override
  String get moveStopped => 'Sync is not running. Reopen myPresenter to start it.';

  @override
  String get moveLoginItems => 'Check Login Items';

  @override
  String get moveWaiting => 'Waiting for sync';

  @override
  String get moveBegin => 'Start transfer';

  @override
  String get moveAccept => 'Restore on this computer';

  @override
  String get moveBack => 'Back';

  @override
  String get moveBrowse => 'Browse';

  @override
  String get moveCopied => 'Copied';

  @override
  String get moveExists => 'A full copy is already available.';

  @override
  String get cueReconnect => 'Check the screens after the booth reconnects';

  @override
  String get openCardInEdit => 'Open in Edit';

  @override
  String get findEmergency => 'black screen blank screen no lyrics missing picture stuck emergency';

  @override
  String get findAudio => 'sound volume speaker audio output mixer';

  @override
  String get suggestedSegment => 'Suggested';

  @override
  String get libraryUsedHere => 'Already used';

  @override
  String get deckClickSlide => 'Select a slide to show it live';

  @override
  String get deckClickTwice => 'Select once to cue. Select again to go live.';

  @override
  String get deckClickOnly => 'Next segment';

  @override
  String get deckEnd => 'End of segment';

  @override
  String deckExcerpt(int start, int end) {
    return 'Slides $start–$end';
  }

  @override
  String get deckVideo => 'Arrange slides & videos';

  @override
  String get deckVideoImport => 'Import video…';

  @override
  String get deckVideoHint => 'Drag a slide or video into place. Changes save automatically in this rundown.';

  @override
  String deckVideoAfter(int n) {
    return 'After slide $n';
  }

  @override
  String get deckVideoNext => 'Continue automatically when the video ends';

  @override
  String get deckVideoTarget => 'Select a slide to insert the video after it.';

  @override
  String get deckVideoSearch => 'Search videos';

  @override
  String get deckVideoEmpty => 'No videos in Posters & videos.';

  @override
  String get deckVideoFailed => 'Could not import this video. Check the file and try again.';

  @override
  String get deckVideoLive => 'Select another cue before changing the order.';

  @override
  String get slideOrder => 'Arrange slides';

  @override
  String get slideOrderHint =>
      'Drag an image or use the arrows. Changes save immediately for all cards that use this presentation.';

  @override
  String get slideOrderLive => 'End the live presentation before you change the order.';

  @override
  String get slideOrderRange => 'This card uses a range of slides. Check the page range after you reorder the slides.';

  @override
  String get slideOrderStale => 'The presentation changed. Close and reopen this panel to see the latest order.';

  @override
  String slideInitialPosition(String n) {
    return 'Original position $n';
  }

  @override
  String get slideEarlier => 'Move up';

  @override
  String get slideLater => 'Move down';

  @override
  String get imageSlides => 'Slides from images';

  @override
  String get imagePick => 'Choose images';

  @override
  String get imageSlidesHint => 'Select PNG or JPG files. Each image becomes one slide.';

  @override
  String get imageFailed => 'This image could not be read. Check the file before you save.';

  @override
  String get imageDeckName => 'Presentation title';

  @override
  String get imageDeckSave => 'Create presentation';

  @override
  String get imageDeckSaved => 'Presentation saved in the library.';

  @override
  String get deckStepName => 'Step';

  @override
  String get canvaImport => 'Import from Canva';

  @override
  String get canvaSyncing => 'Syncing';

  @override
  String get canvaWaiting => 'Waiting for the connection. myPresenter will retry automatically.';

  @override
  String get canvaSyncNow => 'Update from Canva';

  @override
  String get canvaAuto => 'Auto-update is on, including during Live.';

  @override
  String get canvaChecking => 'Checking Canva for changes…';

  @override
  String canvaChecked(String time) {
    return 'Up to date · $time';
  }

  @override
  String canvaUpdated(String time) {
    return 'Update applied · $time';
  }

  @override
  String get canvaRetry => 'Could not check Canva. The last copy is still available.';

  @override
  String get canvaNoLink => 'This copy has no saved link. Import it from Canva again.';

  @override
  String get presentationActions => 'Presentation actions';

  @override
  String get canvaAddress => 'Speaker remote';

  @override
  String get phoneShow => 'Show QR code and link';

  @override
  String get phoneHide => 'Hide QR code';

  @override
  String get phoneStable =>
      'This link stays with this presentation. Anyone with the link can change slides while it is live.';

  @override
  String get phoneShort => 'Scan the QR code or type this address within 2 minutes.';

  @override
  String get phoneCopy => 'Copy link';

  @override
  String get phoneCopied => 'Link copied';

  @override
  String get phoneCopyFailed => 'Copy the address above.';

  @override
  String get phoneLocalOnly => 'Use local network';

  @override
  String get phonePending => 'Link unavailable. Check Booth access and the internet connection.';

  @override
  String get phoneTry => 'Try again';

  @override
  String get canvaAnimation => 'Animation';

  @override
  String get canvaSaved => 'Saved at the booth';

  @override
  String get canvaLink => 'Public view link';

  @override
  String get canvaHint =>
      'In Canva, select Share → Public view link → Copy link. You cannot use an “Anyone with the link” collaboration link.';

  @override
  String get canvaPrepare => 'Prepare slides';

  @override
  String get canvaQueued => 'Waiting for the booth';

  @override
  String get canvaValidating => 'Checking the public link';

  @override
  String get canvaOpening => 'Opening the presentation';

  @override
  String get canvaSavingSlides => 'Saving slides';

  @override
  String get canvaSavingMedia => 'Recording media';

  @override
  String get canvaFinishing => 'Checking the opening slide';

  @override
  String get canvaSaving => 'Saving to the library';

  @override
  String canvaElapsed(String time) {
    return 'Elapsed $time';
  }

  @override
  String canvaStepsSaved(int count) {
    return '$count steps saved';
  }

  @override
  String canvaLastUpdate(int seconds) {
    return 'Last booth update $seconds s ago.';
  }

  @override
  String get canvaBackground => 'Continue in background';

  @override
  String get canvaReopen => 'Select Canva again to see progress or the result.';

  @override
  String get canvaComplete => 'Canva ready';

  @override
  String get canvaFailed => 'Check Canva';

  @override
  String get canvaUnavailable =>
      'No confirmation from the booth. Check your connection and the library before you retry.';

  @override
  String get canvaFirstStill => 'Slide 1 will use the saved image. The booth could not verify its animation or audio.';

  @override
  String get canvaLinkError => 'Use a Canva public view link. Select Share → Public view link → Copy link.';

  @override
  String get canvaBrowserError => 'Check that Chrome or Edge can start on the booth computer. Try again.';

  @override
  String get canvaStorageError => 'Check free space on the booth computer. Try again.';

  @override
  String get canvaLimitError =>
      'The presentation is too large or took too long to prepare. Split it into shorter presentations.';

  @override
  String get canvaViewerError =>
      'Could not verify all slides. Check the Internet connection and public link. For video or unsupported content, use a separate media card or a PDF.';

  @override
  String canvaSummary(int pages, int clips) {
    return '$pages slides · $clips motion clips';
  }

  @override
  String canvaResult(int pages, int steps, int clips) {
    return '$pages pages · $steps steps · $clips motion clips';
  }

  @override
  String canvaReview(String steps) {
    return 'Steps $steps use still images. Check their motion and audio.';
  }

  @override
  String get canvaStatic => 'No motion was detected in the public view. Slides use the booth transition.';

  @override
  String get canvaReady => 'You can present offline.';

  @override
  String get phonePair => 'Pair phone or tablet';

  @override
  String get phoneStop => 'Disconnect phone';

  @override
  String get phoneActive => 'Phone connected';

  @override
  String get phoneScan => 'Use the same trusted network as the booth. Scan within 2 minutes.';

  @override
  String get phoneProblem => 'Check the booth network. Pair the phone again.';

  @override
  String get phoneExpired => 'The code expired. Pair the phone again.';

  @override
  String get phoneQr => 'QR code for this presentation';

  @override
  String get deckRemote => 'Slide remote';

  @override
  String get deckEnable => 'Enable slide remote';

  @override
  String get deckStop => 'Disable slide remote';

  @override
  String get deckRemoteCheck => 'Test each button. The slide stays on air.';

  @override
  String get deckScope => 'Works in Live and Edit until you leave this card';

  @override
  String get deckUnsupported => 'Use a remote with Page Up and Page Down. Test both buttons again.';

  @override
  String get deckPrevious => 'Previous slide';

  @override
  String get deckNext => 'Next slide';

  @override
  String get deckReceived => 'Detected';

  @override
  String get deckRemoteFirst => 'First slide. Use Page Down.';

  @override
  String get deckRemoteLast => 'Last slide. Use Page Up.';

  @override
  String get deckRemoteOff => 'Select Slide remote to enable Page Up and Page Down';

  @override
  String get deckRemoteSingle =>
      'This card has one slide. Use the remote with a presentation that has at least two slides.';

  @override
  String get deckRemoteIdle => 'Page keys work on live presentations with manual playback. Use ← or → for the rundown.';

  @override
  String get deckRemoteUpdate => 'Update the booth to use a slide remote. Use ← or → for the rundown.';

  @override
  String get deckRemoteUnconfirmed => 'Remote stopped. Check the slide on air.';

  @override
  String get deckRemoteActive => 'Remote on';

  @override
  String get monitorLastCue => 'Last known cue';

  @override
  String get monitorFromBooth => 'Booth output';

  @override
  String get undoSpelling => 'Undo correction';

  @override
  String get draftStorageUnavailable => 'Draft recovery unavailable. Save before leaving.';

  @override
  String get draftRecoverTitle => 'Open your unsaved lyrics?';

  @override
  String get draftSongTitle => 'Open your song draft?';

  @override
  String draftSongBody(String title) {
    return 'Your draft has the title “$title”. Open a separate copy to keep the booth version unchanged.';
  }

  @override
  String get draftRecoverBody =>
      'The booth has different lyrics. Open your text as a separate draft to compare the two versions.';

  @override
  String get draftKeepSaved => 'Keep booth version';

  @override
  String get draftOpenCopy => 'Open draft';

  @override
  String get draftRestored => 'Draft restored on this device';

  @override
  String get draftUnavailable => 'The original changed. Check the saved version.';

  @override
  String get editUndoRemove => 'Restore removed card';

  @override
  String get editUndoDisplay => 'Undo display change';

  @override
  String get editUndoClear => 'Restore previous output';

  @override
  String get editUndoClearAll =>
      'Restore everything that Clear all removed: slide, background, music, Stage message, timer and graphics';

  @override
  String get editUndoTimer => 'Undo timer reset';

  @override
  String get webControlBrief => 'Web control';

  @override
  String get show => 'Show';

  @override
  String get plan => 'Plan';

  @override
  String get edit => 'Edit';

  @override
  String get screens => 'Screens';

  @override
  String get search => 'Search';

  @override
  String get clearSearch => 'Clear search';

  @override
  String get playlist => 'Rundown';

  @override
  String get live => 'Live';

  @override
  String get next => 'Next';

  @override
  String get cleared => 'Cleared';

  @override
  String slides(int n) {
    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: '$n slides', one: '1 slide');
    return '$_temp0';
  }

  @override
  String slideOf(int a, int b) {
    return 'Slide $a of $b';
  }

  @override
  String get emptySlide => 'Empty slide';

  @override
  String get pictureSlide => 'Picture slide';

  @override
  String get look => 'All outputs except Stage';

  @override
  String get stage => 'Stage';

  @override
  String get message => 'Message to Stage';

  @override
  String get messageShort => 'Message';

  @override
  String get props => 'Graphics';

  @override
  String get timers => 'Timers';

  @override
  String get msgHint => 'Type a Stage message';

  @override
  String get showMsg => 'Show';

  @override
  String get hideMsg => 'Hide';

  @override
  String msgOn(String m) {
    return 'On Stage · “$m”';
  }

  @override
  String get msgOff => 'No message on Stage';

  @override
  String get noReceiver => 'Not connected to a screen';

  @override
  String receivers(int n) {
    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: '$n receivers', one: '1 receiver');
    return '$_temp0';
  }

  @override
  String get vmixPgm => 'vMix PGM';

  @override
  String get vmixPvw => 'vMix PVW';

  @override
  String get otherOutputs => 'Other outputs';

  @override
  String get audio => 'Audio';

  @override
  String get stop => 'Stop';

  @override
  String get play => 'Play';

  @override
  String get nextTrack => 'Next track';

  @override
  String get noSound => 'No audio on air';

  @override
  String get audioPlaylist => 'Audio tracks';

  @override
  String get clearTitle => 'Clear layers';

  @override
  String get clearAll => 'Clear all';

  @override
  String get endLive => 'End Live';

  @override
  String get resetRunBody => 'This resets progress and timers and restores skipped cards.';

  @override
  String get endLiveTitle => 'End this live session?';

  @override
  String get endLiveBody =>
      'The screens will clear. Audio and the Stage timer will stop. Speakers can upload files again. Rundown progress stays saved.';

  @override
  String get endLiveTip => 'Stop the show and keep rundown progress';

  @override
  String get endLiveChanged => 'The live position changed. Check the current card before you end Live.';

  @override
  String get clearAllEffect => 'Stops music and the Stage timer. The session stays live.';

  @override
  String get liveDuration => 'Live duration';

  @override
  String get clearMedia => 'Background';

  @override
  String get clearProps => 'Graphics';

  @override
  String get clearAudio => 'Audio';

  @override
  String get clearMsg => 'Stage message';

  @override
  String get clearSlideFull => 'Clear slide';

  @override
  String get clearMediaFull => 'Clear background';

  @override
  String get clearPropsFull => 'Clear graphics';

  @override
  String get clearAudioFull => 'Clear audio';

  @override
  String get clearMsgFull => 'Clear Stage message';

  @override
  String get clearMore => 'More screen controls';

  @override
  String get start => 'Start';

  @override
  String get pause => 'Pause';

  @override
  String get reset => 'Reset';

  @override
  String over(String t) {
    return '$t over';
  }

  @override
  String get nextBox => 'Next';

  @override
  String get endOfPlaylist => 'End of rundown';

  @override
  String get keysShow => 'Space · Next slide';

  @override
  String keysType(String field) {
    return 'Typing in $field · Esc to exit';
  }

  @override
  String coreMs(int ms) {
    return 'Core $ms ms';
  }

  @override
  String get coreOk => 'Core connected';

  @override
  String get coreSlow => 'Waiting for the core…';

  @override
  String get coreLost => 'Core not answering';

  @override
  String get boothAccess => 'Booth access';

  @override
  String get boothLoading => 'Loading booth access…';

  @override
  String get boothAccessFailed => 'Could not confirm booth access. Try again.';

  @override
  String get boothName => 'Booth name';

  @override
  String get boothNameCheck => 'Use 1–80 characters';

  @override
  String get boothOff => 'Access is off. Remote sessions are closed.';

  @override
  String get boothOnline => 'Online';

  @override
  String get boothWaiting => 'Waiting for the gateway';

  @override
  String get boothIdCopied => 'ID copied';

  @override
  String get boothDevices => 'Registered devices';

  @override
  String get boothNoDevices => 'No devices have access to this booth yet.';

  @override
  String get boothDisconnect => 'Disconnect';

  @override
  String boothDisconnectDevice(String device) {
    return 'Disconnect $device';
  }

  @override
  String get boothDisconnectTitle => 'Disconnect this device?';

  @override
  String boothDisconnectBody(String device) {
    return '$device will lose access to this booth. Other devices stay connected. The screens do not change.';
  }

  @override
  String get boothDisconnected => 'Device disconnected';

  @override
  String get boothDisconnectFailed => 'Could not confirm the disconnection. Check the device list.';

  @override
  String get boothHistory => 'Access history';

  @override
  String get boothNoHistory => 'No remote access yet';

  @override
  String boothLocation(String location) {
    return 'Approximate location: $location';
  }

  @override
  String get boothUnknownLocation => 'Location unavailable';

  @override
  String get boothMoreHistory => 'Show all sessions';

  @override
  String get boothLessHistory => 'Show recent sessions';

  @override
  String get boothLocalApi => 'Local API';

  @override
  String get boothMonitor => 'Monitoring';

  @override
  String get webAccessTitle => 'Connect to a booth';

  @override
  String get webAccessHint => 'Find both codes in Settings > Booth access on the booth computer';

  @override
  String get webAccessId => 'Access ID';

  @override
  String get webAccessPasscode => 'Passcode';

  @override
  String get webAccessAction => 'Connect';

  @override
  String get webAccessConnecting => 'Connecting…';

  @override
  String get webAccessExpired => 'Session ended. Enter the current access ID and passcode to reconnect.';

  @override
  String get webAccessRetry => 'Cannot reach the access service. Retrying automatically…';

  @override
  String get webAccessRefused => 'Access denied. Check the access ID and passcode on the booth computer.';

  @override
  String get webMonitorHint => 'Monitoring only. Take control to edit or change slides.';

  @override
  String get webControlRequestHint => 'To edit or change slides, select Monitoring, then Take browser control';

  @override
  String get webDisconnect => 'Disconnect this browser';

  @override
  String get webDisconnectHint => 'End this session. You’ll need the access ID and passcode to reconnect.';

  @override
  String get webTakeControl => 'Take browser control';

  @override
  String get webTakeControlHint => 'The other browser will switch to Monitoring. The booth keeps control.';

  @override
  String get webReleaseControl => 'Release browser control';

  @override
  String get webControlTaken => 'Control transferred to another browser';

  @override
  String get webControlUnavailable => 'Browser control is off or another browser has control';

  @override
  String get boothAllowWebControl => 'Allow browser control';

  @override
  String get boothAllowWebControlHint => 'One browser can control the show. The booth keeps full control.';

  @override
  String get boothControlledFromWeb => 'A browser is operating remotely. This booth keeps full control.';

  @override
  String get webOperating => 'Controlling';

  @override
  String get webOperatingHint => 'This browser and the booth can control the show';

  @override
  String get webReleaseControlHint => 'Return this browser to monitoring. The booth keeps full control.';

  @override
  String get boothControlSession => 'Show control';

  @override
  String get webAccessWait => 'Access is temporarily limited. Try again later.';

  @override
  String get webAccessUnavailable => 'The access service is unavailable. Try again.';

  @override
  String get webBoothOnline => 'Booth online';

  @override
  String get webLastData => 'Last known data. Live controls are paused.';

  @override
  String get webBoothLost => 'Disconnected';

  @override
  String webLastContact(String time) {
    return 'Last response at $time';
  }

  @override
  String get coreConnecting => 'Connecting to the core…';

  @override
  String outputsSending(int n) {
    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: '$n outputs sending', one: '1 output sending');
    return '$_temp0';
  }

  @override
  String withoutReceiver(int n) {
    return '$n without receiver';
  }

  @override
  String viewing(String name) {
    return 'On air · $name';
  }

  @override
  String get viewingNone => 'Not on air';

  @override
  String get backToLive => 'Back to Live';

  @override
  String get backToEdit => 'Back to rundown';

  @override
  String get editDiscardText => 'The draft has unsaved text';

  @override
  String get editDiscardTitle => 'Discard this draft?';

  @override
  String get editDiscardBody => 'The title and lyrics are unsaved';

  @override
  String get editKeepEditing => 'Keep editing';

  @override
  String editSongDraft(String shortcut) {
    return 'Draft · $shortcut to refine or save';
  }

  @override
  String get noteSlide => 'Slide cleared';

  @override
  String get noteMedia => 'Background cleared';

  @override
  String get noteProps => 'Graphics cleared';

  @override
  String get noteAudio => 'Audio layer cleared';

  @override
  String get noteMessage => 'Stage message cleared';

  @override
  String get noteAll => 'All cleared';

  @override
  String noteLook(String name) {
    return 'Active preset · $name';
  }

  @override
  String noteReset(String name) {
    return 'Timer reset · $name';
  }

  @override
  String get undo => 'Undo';

  @override
  String get nothingToUndo => 'Nothing to undo';

  @override
  String get notSent => 'No confirmation. Check Live before you retry.';

  @override
  String refused(String why) {
    return 'Screens unchanged. $why';
  }

  @override
  String get lostBanner => 'Connection lost. Reconnecting…';

  @override
  String goTo(String n) {
    return 'Go to slide $n';
  }

  @override
  String get nothingLive => 'Nothing on air';

  @override
  String get pressSpace => 'Press Space to show the first slide';

  @override
  String get notInLibrary => 'Not in the library';

  @override
  String get noPlaylist => 'No rundown yet';

  @override
  String get auto => 'Follow card';

  @override
  String get autoTag => 'From card';

  @override
  String get autoLookTip => 'Use the slide preset or the default for its content type';

  @override
  String get kindFullPicture => 'Announcement';

  @override
  String get kindLyrics => 'Lyrics';

  @override
  String get kindScripture => 'Scripture';

  @override
  String get kindPresentation => 'Sermon';

  @override
  String nextIn(String time) {
    return 'In $time';
  }

  @override
  String get nextAfterVideo => 'After the video';

  @override
  String get noLooks => 'No display presets';

  @override
  String get settings => 'Settings';

  @override
  String get tileFit => 'Fit to panel';

  @override
  String get tileSmall => 'Small previews';

  @override
  String get tileLarge => 'Large previews';

  @override
  String get liveEditBar => 'The screens update as you type';

  @override
  String get mediaItem => 'Media';

  @override
  String get close => 'Close';

  @override
  String get keysTitle => 'Keys';

  @override
  String get moreMessages => 'More messages';

  @override
  String get moreMessagesShort => 'More';

  @override
  String get moreSongParts => 'More song sections';

  @override
  String get laterBuild => 'Not available yet';

  @override
  String get stageNote => 'Stage note';

  @override
  String deviceMissing(String device) {
    return 'Audio device $device is unavailable. Check the computer’s sound output.';
  }

  @override
  String get defaultDevice => 'Default audio device';

  @override
  String videoSound(String name) {
    return 'Video audio · $name';
  }

  @override
  String get clip => 'Clip';

  @override
  String get clipReset => 'Audio reached the limit. Reset the peak indicator.';

  @override
  String get level => 'Output level';

  @override
  String get stageOnly => 'Stage only';

  @override
  String get searchEverywhere => 'Search all';

  @override
  String get searchHint => 'Find songs, verses or menus';

  @override
  String get translation => 'Translation';

  @override
  String get newTestamentOnly => 'Matthew to Revelation only';

  @override
  String verses(int n) {
    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: '$n verses', one: '1 verse');
    return '$_temp0';
  }

  @override
  String firstVerses(int n) {
    return 'Showing the first $n verses. Add a word to narrow the results.';
  }

  @override
  String noVerses(String bible, String words) {
    return 'No verse in $bible has all of “$words”. Try fewer words.';
  }

  @override
  String notInBible(String bible, String reference) {
    return '$bible has only Matthew to Revelation. Choose another translation for “$reference”.';
  }

  @override
  String noSuchVerse(String bible, String reference) {
    return '$bible has no verses for “$reference”. Check the chapter and verse.';
  }

  @override
  String get biblesLoading => 'Loading Bibles…';

  @override
  String get biblesUnavailable => 'Reload Bibles';

  @override
  String resumeInterruptedPage(Object number) {
    return 'Return to presentation · slide $number';
  }

  @override
  String cueInterruptedPage(Object number) {
    return 'Cue presentation · slide $number';
  }

  @override
  String get addScripture => 'Add and cue';

  @override
  String get choose => 'Choose';

  @override
  String get pickPlaylist => 'Select a rundown first';

  @override
  String scriptureAdded(String name) {
    return 'Next in the rundown · $name. Press Space to show it.';
  }

  @override
  String noMatch(String query) {
    return 'No results for “$query”. Try fewer words.';
  }

  @override
  String get kindSong => 'Song';

  @override
  String get kindReading => 'Reading';

  @override
  String get kindDeck => 'Presentation';

  @override
  String get kindItem => 'Rundown card';

  @override
  String get kindAction => 'Action';

  @override
  String kindBible(String bible) {
    return 'Bible · $bible';
  }

  @override
  String get notInPlaylist => 'Not in rundown';

  @override
  String get paletteCue => 'Cue';

  @override
  String get paletteViewCard => 'View card';

  @override
  String get paletteViewTip => 'View slides without changing the next cue';

  @override
  String get paletteGoesLive => 'Changes Live';

  @override
  String get paletteCueExisting => 'Cue saved card';

  @override
  String get paletteOpen => 'Cue without adding';

  @override
  String get paletteGo => 'Open';

  @override
  String get findKeys => 'keyboard shortcuts hotkeys';

  @override
  String get findAddContent => 'add content presentation slides song lyrics picture video poster scripture';

  @override
  String get findLibrary => 'library collection songs lyrics media files';

  @override
  String get findPresets => 'display presets design styles font color text layout';

  @override
  String get findOutputs => 'outputs screen projector monitor TV OBS NDI stage audience';

  @override
  String get findStageTimer => 'stage timer countdown clock';

  @override
  String get findReadiness => 'readiness check issues system connection';

  @override
  String get findSettings => 'settings setup options preferences pengaturan setelan';

  @override
  String get findUndo => 'undo revert back urungkan batalkan';

  @override
  String get findSegmentMedia => 'countdown music background logo segment media hitung mundur musik latar';

  @override
  String get findSongOrder => 'chorus verse bridge refrain repeat order reff bait';

  @override
  String get findSlideRemote => 'remote clicker presenter pointer phone page up down';

  @override
  String get helpJumpTopic => 'Jump in a song';

  @override
  String get helpRemoteTopic => 'Use a slide remote';

  @override
  String get paletteRun => 'Run';

  @override
  String actLook(String name) {
    return 'Apply preset · $name';
  }

  @override
  String actTimerStart(String name) {
    return 'Start timer · $name';
  }

  @override
  String actTimerPause(String name) {
    return 'Pause timer · $name';
  }

  @override
  String actTimerReset(String name) {
    return 'Reset timer · $name';
  }

  @override
  String actOpen(String workspace) {
    return 'Open $workspace';
  }

  @override
  String noteCorrected(int n, String name) {
    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: '$n places', one: '1 place');
    return 'Spelling corrected in $name: $_temp0';
  }

  @override
  String get editArrangement => 'Song order in the library';

  @override
  String get editEveryGroup => 'Lyric order without repeats';

  @override
  String editAddTo(String group) {
    return 'Add $group to the order';
  }

  @override
  String get editMoveEarlier => 'Move up';

  @override
  String get editMoveLater => 'Move down';

  @override
  String get editTakeOut => 'Remove from order';

  @override
  String get editHelp => '[Verse 1] starts a section. A blank line starts a slide.';

  @override
  String get editLyrics => 'Lyrics';

  @override
  String get editName => 'Name';

  @override
  String get editSaved => 'Saved';

  @override
  String get editSaving => 'Saving';

  @override
  String get planPdfUnavailable =>
      'PDFium is unavailable at the booth. Ask the booth operator to update myPresenter, then try again.';

  @override
  String get planPdfUnreadable => 'The booth can’t open this PDF. Export it again and select the new file.';

  @override
  String get planPdfPassword => 'Password required. Select an unlocked PDF.';

  @override
  String get planDeckEmpty => 'No slides found. Select a file with slides.';

  @override
  String get editConflict => 'This presentation changed at the booth. Your changes are unsaved.';

  @override
  String get editUseBooth => 'Use booth version…';

  @override
  String get editUseMine => 'Use my version…';

  @override
  String get editDiscardDraft => 'Discard your changes?';

  @override
  String get editDiscardEffect => 'The latest version from the booth will replace this draft';

  @override
  String get editReplaceBooth => 'Replace the booth version?';

  @override
  String get editReplaceEffect =>
      'This overwrites other operators’ changes. If the presentation is live, the screens update immediately.';

  @override
  String get editReplaceAction => 'Replace booth version';

  @override
  String get editReloadFailed => 'Could not load the booth version. Your draft is still here.';

  @override
  String get editHeld => 'Unsaved';

  @override
  String get editNotSaved => 'Offline. Changes sync when the booth reconnects.';

  @override
  String editRefused(String reason) {
    return 'Not saved: $reason';
  }

  @override
  String get editOnAir => 'The screens update as you type';

  @override
  String editMeaning(String changes) {
    return 'This edit may change the song’s meaning ($changes). Choose which words to keep.';
  }

  @override
  String editChange(String before, String after) {
    return '“$before” to “$after”';
  }

  @override
  String get editKeepChange => 'Keep my change';

  @override
  String get editPutBack => 'Restore original words';

  @override
  String editSuggestion(String before, String after) {
    return 'Suggestion: “$before” to “$after”';
  }

  @override
  String get editAccept => 'Accept';

  @override
  String get editKeepTyped => 'Keep as typed';

  @override
  String editSuggestions(int n, String shortcut) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n spelling suggestions are underlined.',
      one: '1 spelling suggestion is underlined.',
    );
    return '$_temp0 Press $shortcut for the next suggestion.';
  }

  @override
  String editCorrected(String before, String after) {
    return 'Corrected “$before” to “$after”';
  }

  @override
  String get editPictures => 'These slides are images. You cannot edit the text.';

  @override
  String editNothing(String shortcut) {
    return 'In Live, select a card. Press $shortcut to edit it.';
  }

  @override
  String get editOpening => 'Opening card…';

  @override
  String get editOpenFailed => 'Could not open this card. Try again.';

  @override
  String get setlistPaste => 'Paste song list';

  @override
  String get setlistTitles => 'Song list';

  @override
  String get setlistHint =>
      'Enter one title per line. To include lyrics, number the titles and put the lyrics below each one.';

  @override
  String get setlistMatches => 'Library matches';

  @override
  String get setlistMatching => 'Finding songs…';

  @override
  String get operatorNote => 'Note from myPlan';

  @override
  String get operatorNoteCurrent => 'Note for current card';

  @override
  String get setlistMissing => 'No matching songs';

  @override
  String get setlistFixTitle => 'Edit title';

  @override
  String setlistProgress(int ready, int count) {
    return '$ready of $count ready';
  }

  @override
  String get setlistEmpty => 'If a song has several versions, select the one to sing';

  @override
  String get setlistOffline => 'Library unavailable. Check the connection to the booth.';

  @override
  String get setlistUnconfirmed => 'The booth did not confirm the songs. Check the connection and the rundown.';

  @override
  String get setlistChoose => 'Choose a version';

  @override
  String setlistAdd(int count, String segment) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count songs', one: 'one song');
    return 'Add $_temp0 to $segment';
  }

  @override
  String setlistAdded(int count, String segment) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count songs', one: 'One song');
    return '$_temp0 added to $segment';
  }

  @override
  String get editSlides => 'Slides';

  @override
  String get editPreviewAs => 'Preview as';

  @override
  String get editReviewWrap => 'Check a line break';

  @override
  String get editLowerThird => 'The text wraps. Widen the text box or split the slide.';

  @override
  String get editNewSong => 'Create song';

  @override
  String get editNameHint => 'Song title (defaults to first line)';

  @override
  String get editLinesPerSlide => 'Lines per slide';

  @override
  String get editPasteHint => 'Paste or type lyrics';

  @override
  String editCorrections(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n spelling corrections',
      one: '1 spelling correction',
      zero: 'No spelling corrections',
    );
    return '$_temp0';
  }

  @override
  String editSave(String library) {
    return 'Save in $library';
  }

  @override
  String get editCancel => 'Cancel';

  @override
  String editAddToSegment(String segment) {
    return 'Add to $segment';
  }

  @override
  String get editReflowOptions => 'Lyric settings';

  @override
  String get editReflowAuto => 'Fit to screens';

  @override
  String get editFitSaved => 'Check slide breaks';

  @override
  String get editFitSavedFits => 'Slides fit the screens';

  @override
  String get editFitSavedApply => 'Apply breaks';

  @override
  String get editFitSavedApplied => 'Slide breaks saved';

  @override
  String get lyricSplitLive => 'The current slide stays on air. Select it again or advance to use the new breaks.';

  @override
  String get libraryPosterUnavailable => 'Preview unavailable';

  @override
  String get editFitSavedChanged => 'Song or screens changed. Check slide breaks again.';

  @override
  String get editFitSavedOnAir => 'Apply the breaks when this song is off air';

  @override
  String get editFitSavedPending => 'Save the lyrics first';

  @override
  String get editFitSavedFailed => 'Could not check the slide breaks. Try again.';

  @override
  String editFitSavedCount(int n) {
    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: 'Add $n slides', one: 'Add one slide');
    return '$_temp0';
  }

  @override
  String get editReflowPreparing => 'Checking words and arranging slides';

  @override
  String get editReflowRetry => 'Try again';

  @override
  String editReflowIssue(String section, String screen) {
    return '$section needs more space on $screen.';
  }

  @override
  String get editReflowSongBox => 'the lyric box';

  @override
  String editSectionChoose(String heading) {
    return 'Which part repeats at $heading?';
  }

  @override
  String editSectionAmbiguous(int line, String heading) {
    return 'Line $line matches several sections ($heading). Add the section number.';
  }

  @override
  String editSectionMissing(int line, String heading) {
    return 'Line $line refers to $heading. Add the missing lyrics or correct the heading.';
  }

  @override
  String editSectionTooManyRepeats(int line) {
    return 'Line $line repeats a section more than 100 times. Check the number.';
  }

  @override
  String editGoToLyricLine(int line) {
    return 'Go to line $line';
  }

  @override
  String get editPasteMissingSegment => 'Segment unavailable. Select another segment.';

  @override
  String get liveNextCue => 'Next cue';

  @override
  String get healthRateImmediate => 'The new frame rate applies to all outputs immediately.';

  @override
  String livePrepareSlide(int n) {
    return 'Cue from slide $n';
  }

  @override
  String liveScreensHidden(String screens) {
    return 'Hidden · $screens';
  }

  @override
  String get editReviewHiddenTip =>
      'Check hidden screens. Opens Display in Live. All screens stay the same. Press F12 to return to Edit.';

  @override
  String get stagePreparedLocal => 'Stage still follows Live.';

  @override
  String get livePrepared => 'Cued';

  @override
  String get livePreparedLocal => 'Cued · Screens unchanged';

  @override
  String get liveSongPointer => 'Click to go live. Right-click to cue.';

  @override
  String get editNextOnAir => 'Next in Live';

  @override
  String get liveStageTimers => 'Stage timers';

  @override
  String get liveStageTimer => 'Stage timer';

  @override
  String get setStageTimer => 'Set Stage timer';

  @override
  String get saveStageTimer => 'Save timer';

  @override
  String get removeStageTimer => 'Remove timer';

  @override
  String get stageTimerSaved => 'Stage timer saved';

  @override
  String get stageTimerRemoved => 'Stage timer removed';

  @override
  String get segmentStageTimerHint =>
      'The timer starts with the first live card. It continues when you change songs or slides. The audience does not see it.';

  @override
  String get segmentStageTimerLive =>
      'Changes apply the next time this segment starts. The current timer stays the same.';

  @override
  String get stageTimerHint => 'Stage only';

  @override
  String get stageTimerPaused => 'Paused';

  @override
  String get stageTimerEnded => 'Stage timer ended';

  @override
  String get stageTimerEnd => 'End timer';

  @override
  String get stageTimerStart => 'Start timer';

  @override
  String get stageTimerResume => 'Resume';

  @override
  String get stageTimerHidden => 'Stage is hidden';

  @override
  String get stageTimerLength => 'Minutes or mm:ss';

  @override
  String get liveAudio => 'Audio';

  @override
  String get liveStartCue => 'Start';

  @override
  String get liveAdvanceCue => 'Next';

  @override
  String get liveAdvanceInEdit => 'Advance Live';

  @override
  String get practiceAfterLive => 'Practice is available after Live';

  @override
  String get findPractice => 'practice rehearsal simulation rehearse';

  @override
  String get spaceKey => 'Space';

  @override
  String get liveTextOnly => 'Cue text only';

  @override
  String get liveNoPreview => 'No preview';

  @override
  String liveHiddenCount(int n) {
    return '$n hidden';
  }

  @override
  String get liveEnlarge => 'Enlarge preview';

  @override
  String get liveScreens => 'Screens';

  @override
  String get livePresets => 'Presets';

  @override
  String get liveScreensTip => 'Show or hide content on each screen';

  @override
  String get liveVisibility => 'Show content on';

  @override
  String livePresetActive(String name) {
    return 'Active preset · $name';
  }

  @override
  String get liveCardLayout => 'Using the card’s layout';

  @override
  String get liveOutputHidden => 'Content hidden';

  @override
  String get liveOutputResume => 'Show the current slide on this screen';

  @override
  String get liveOutputHide => 'Hide content on this screen';

  @override
  String get liveClickToCue => 'Click to cue. Click again or press Space to go live.';

  @override
  String get liveSongClick => 'Select a section or slide to show it live';

  @override
  String liveSectionFromSlide(int n) {
    return 'Show this section from slide $n';
  }

  @override
  String get liveSending => 'Sending…';

  @override
  String get liveCancelCue => 'Cancel cue';

  @override
  String get liveReturnCue => 'Resume rundown order';

  @override
  String get liveTimerSet => 'Set time left';

  @override
  String get liveTimerInput => 'Time left (mm:ss)';

  @override
  String get liveNoTimers => 'No timers in this library';

  @override
  String get liveNoTracks => 'No music in this library';

  @override
  String get livePrepareNext => 'Cue this card';

  @override
  String get liveTools => 'Live tools';

  @override
  String get livePrepareMedia => 'Prepare media';

  @override
  String get liveMediaMeta => 'Picture or video';

  @override
  String get liveMediaChoose => 'Choose file…';

  @override
  String get liveMediaPaste => 'Paste file path';

  @override
  String get liveMediaPreparing => 'Preparing the file…';

  @override
  String get liveMediaPathError => 'Select an image or video, or paste its full path';

  @override
  String get liveMediaNeedsRundown => 'Open a rundown to add media';

  @override
  String get liveMediaAddAtEnd => 'Add at end';

  @override
  String liveMediaAddAfter(String name) {
    return 'Add after $name';
  }

  @override
  String get orderCard => 'This card only';

  @override
  String get orderTemplate => 'This template';

  @override
  String get orderDrag => 'Drag to reorder';

  @override
  String get orderAdd => 'Add section';

  @override
  String orderUntitled(int n) {
    return 'Section $n';
  }

  @override
  String orderActions(String name, int n) {
    return 'Actions for $name at position $n';
  }

  @override
  String get orderStale => 'The card changed. Open the song order again.';

  @override
  String get orderFailed => 'Could not save the order. Try again.';

  @override
  String get orderUnavailable => 'This card uses part of the song. Keep its first and last slides.';

  @override
  String get orderLibraryLive => 'The song is live. Change the default order after the song ends.';

  @override
  String get orderNoSection => 'Type [Verse 1] or [Chorus] above the lyrics';

  @override
  String get orderUnavailableSection => 'No active slides';

  @override
  String get orderUndo => 'Undo order change';

  @override
  String orderKey(String key) {
    return 'Press $key in Live to go to this section';
  }

  @override
  String livePartKey(String key) {
    return 'Press $key to show this section immediately';
  }

  @override
  String get orderSave => 'Saving order…';

  @override
  String get lyricOptions => 'Review options';

  @override
  String get lyricAllHint => 'Spelling, chorus and slide breaks';

  @override
  String get lyricReviewAllBusy => 'Checking spelling, chorus and slide breaks';

  @override
  String get lyricReviewBreaksBusy => 'Checking slide breaks';

  @override
  String get lyricReviewWordsBusy => 'Checking spelling and references';

  @override
  String get lyricReviewCancel => 'Cancel review';

  @override
  String get lyricReviewCanceled => 'Review canceled. The lyrics did not change.';

  @override
  String lyricReviewElapsed(int n) {
    return '$n s';
  }

  @override
  String get lyricReviewNext => 'Next suggestion';

  @override
  String get lyricReviewRerun => 'Lyrics changed. Refine again for new suggestions.';

  @override
  String get lyricReviewApplyBusy => 'Saving slide breaks';

  @override
  String get lyricReviewClose => 'Close review';

  @override
  String get lyricReviewIgnore => 'Keep current slide';

  @override
  String get lyricReviewSaveBusy => 'Saving song';

  @override
  String get lyricReviewError => 'Some checks failed. Run the review again.';

  @override
  String get lyricReviewDraft => 'Order for this card';

  @override
  String lyricDraftReady(int n) {
    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: '$n sections', one: '1 section');
    return '$_temp0';
  }

  @override
  String get lyricDraftGuide => 'Refine the lyrics before saving';

  @override
  String get lyricDraftExisting => 'This song is already in the library';

  @override
  String get lyricDraftOriginal => 'Restore original lyrics';

  @override
  String get lyricReviewComplete => 'Review complete';

  @override
  String lyricReviewActions(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n changes to review',
      one: '1 change to review',
    );
    return '$_temp0';
  }

  @override
  String get lyricReviewWordingDone => 'No word changes suggested';

  @override
  String get lyricReviewPrevious => 'Previous suggestion';

  @override
  String get lyricKeep => 'Keep';

  @override
  String get orderPick => 'Choose another order';

  @override
  String get orderForService => 'Song order';

  @override
  String get orderUseLibrary => 'Use library order';

  @override
  String get orderRepeat => 'Repeat';

  @override
  String get orderLivePending => 'Saved. Live still uses the previous order.';

  @override
  String get orderKeepLive => 'Show another section before you remove the one on air';

  @override
  String get orderPartsMissing => 'Some parts are missing. Check the order.';

  @override
  String get libraryAll => 'All';

  @override
  String get librarySongs => 'Songs';

  @override
  String get libraryReadings => 'Scripture';

  @override
  String get libraryDecks => 'Presentations';

  @override
  String get libraryDeckFilter => 'Search titles or slide text';

  @override
  String get librarySeeSlides => 'View slides';

  @override
  String get libraryDeckList => 'Back to presentations';

  @override
  String get libraryDeckAdd => 'Add to rundown…';

  @override
  String get libraryUseChanged => 'This card has changed. Check the list again.';

  @override
  String libraryLocations(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Used on $count cards',
      one: 'Used on 1 card',
    );
    return '$_temp0';
  }

  @override
  String libraryOpenUse(String name, String segment) {
    return 'Open $name in $segment';
  }

  @override
  String libraryAlreadyHere(String segment) {
    return 'Already in $segment';
  }

  @override
  String get libraryOtherCollection => 'Found in other collections';

  @override
  String get libraryShowMatches => 'Show matches';

  @override
  String libraryInCollection(String collection) {
    return 'No matches in $collection';
  }

  @override
  String get libraryMedia => 'Images and videos';

  @override
  String get libraryAddContent => 'Add content';

  @override
  String get presetCompareScreens => 'Compare screens';

  @override
  String get presetOneScreen => 'Show one screen';

  @override
  String get presetDetails => 'Layers and styles';

  @override
  String get presetScope => 'Changes apply to slides that use this preset';

  @override
  String get libraryNoMedia => 'No media found';

  @override
  String get libraryMediaAtBooth => 'Add a picture or video to the library on the booth computer';

  @override
  String get libraryDecksAtBooth => 'Import a PDF or PowerPoint file into the library on the booth computer';

  @override
  String get deckUpload => 'Import presentation';

  @override
  String get deckPickAnother => 'Replace presentation file';

  @override
  String get deckPickRetry => 'Select presentation';

  @override
  String get deckCardFiles => 'Presentation files';

  @override
  String get deckUnreadable => 'Unreadable';

  @override
  String get deckRetryHint => 'The card keeps its position and title. The previous file stays attached.';

  @override
  String get mediaDrop => 'You can also drop a picture or MP4 video here.\nPictures up to 24 MB, videos up to 512 MB.';

  @override
  String get deckDrop => 'You can also drop a PDF or PPTX file here.\nMaximum file size 64 MB.';

  @override
  String get deckInSegment => 'To upload a PDF or PowerPoint file, open Add content in the destination segment';

  @override
  String deckSending(int progress) {
    return 'Uploading $progress%';
  }

  @override
  String get deckScanning => 'Checking the file…';

  @override
  String get deckArriving => 'Waiting for the booth…';

  @override
  String get deckPreparing => 'Preparing slides…';

  @override
  String deckReady(String name, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count slides ready',
      one: '1 slide ready',
    );
    return '$name · $_temp0';
  }

  @override
  String get deckInvalid => 'Select a PDF or PPTX file. If PowerPoint import fails, export the presentation as a PDF.';

  @override
  String get deckTooLarge => 'Choose a file up to 64 MB';

  @override
  String get deckRejected => 'The booth could not accept this file. Check the file and try again.';

  @override
  String get deckDelayed => 'Transfer not confirmed. Check the card before you retry.';

  @override
  String get deckNotImported => 'The file reached the booth. Open the card to retry the import.';

  @override
  String get deckUnavailable => 'Upload service unavailable. Try again later.';

  @override
  String get libraryMissingFile => 'File missing';

  @override
  String get libraryPicture => 'Image';

  @override
  String get libraryVideo => 'Video';

  @override
  String get libraryLoading => 'Loading media…';

  @override
  String get librarySearching => 'Searching…';

  @override
  String get librarySearchFailed => 'Library unavailable. Check the booth connection.';

  @override
  String get libraryChooseSegment => 'Choose a segment';

  @override
  String get libraryAddSegmentFirst => 'Add a segment first';

  @override
  String get libraryCollections => 'Collections';

  @override
  String get libraryAllCollections => 'All collections';

  @override
  String get libraryCollection => 'Collection';

  @override
  String get libraryNoCollection => 'No collection';

  @override
  String get libraryNewCollection => 'Create collection';

  @override
  String get libraryCollectionName => 'Collection name';

  @override
  String get librarySaveCollection => 'Save collection';

  @override
  String get libraryCollectionNameError => 'Use 1 to 80 characters';

  @override
  String get libraryCollectionSaveError => 'Could not save the collection. Try again.';

  @override
  String get practiceTitle => 'Practice';

  @override
  String get practiceOffer => '5-minute practice';

  @override
  String get practiceHide => 'Hide the practice';

  @override
  String get practiceHideTip =>
      'Hide the practice. Removes this offer from Live on this computer. Practice stays in Help.';

  @override
  String get practiceNoOutput => 'Practice without outputs';

  @override
  String get practiceClose => 'Close practice';

  @override
  String get practiceSong => 'A song for practice';

  @override
  String get practiceVerse1 => 'Verse 1';

  @override
  String get practiceVerse2 => 'Verse 2';

  @override
  String get practiceChorus => 'Chorus';

  @override
  String get practiceLine1 => 'A new day begins';

  @override
  String get practiceLine2 => 'We come together with joy';

  @override
  String get practiceLine3 => 'We give thanks together';

  @override
  String get practiceLine4 => 'Your love is with us';

  @override
  String get practiceStartHint => 'Press Space, or select Start below';

  @override
  String get practiceJumpHint => 'Select Chorus above the slides';

  @override
  String get practiceClearHint => 'Press F1, or select Clear all below';

  @override
  String get practiceDoneHint => 'Press Esc to close practice';

  @override
  String get libraryPickBackground => 'Choose a background for this card';

  @override
  String get libraryUseBackground => 'Use as background';

  @override
  String get libraryUseSongBackground => 'Restore default background';

  @override
  String get libraryBackgroundItemMissing => 'Card unavailable. Choose another card.';

  @override
  String get replaceCardBackground => 'Replace background';

  @override
  String replaceCardBackgroundFor(String name) {
    return 'Replace background on “$name”';
  }

  @override
  String get rundownShowList => 'Show list';

  @override
  String get rundownShowPictures => 'Show pictures';

  @override
  String editSongSaved(String name) {
    return '$name saved';
  }

  @override
  String get editNoLyrics => 'Select Refine lyrics to preview slides';

  @override
  String editBackToShow(String shortcut) {
    return 'Back to Live ($shortcut)';
  }

  @override
  String get planLibraries => 'Libraries';

  @override
  String get planAll => 'All';

  @override
  String get planPlaylists => 'Rundowns';

  @override
  String get planSearchHint => 'Search titles or lyrics';

  @override
  String get planSearchField => 'Library search';

  @override
  String get planName => 'Name';

  @override
  String get planLibrary => 'Library';

  @override
  String get planFirstLine => 'First line';

  @override
  String get planMatchingLine => 'Matching line';

  @override
  String get planSlides => 'Slides';

  @override
  String get planAdd => 'Add';

  @override
  String planAddTip(String shortcut) {
    return 'Add after selection ($shortcut)';
  }

  @override
  String planNoMatch(String q) {
    return 'No results for “$q”. Try fewer words.';
  }

  @override
  String planFirstOf(int n, int total) {
    return 'Showing $n of $total. Add a search word to narrow the list.';
  }

  @override
  String get planAddSection => 'Add segment';

  @override
  String get planAddNote => 'Add Stage note';

  @override
  String get planCheck => 'Readiness';

  @override
  String readyThings(int n) {
    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: '$n things to check', one: '1 thing to check');
    return '$_temp0';
  }

  @override
  String get readyAll => 'Ready';

  @override
  String readyFileMissing(String kind, int cards) {
    String _temp0 = intl.Intl.selectLogic(kind, {'video': 'video', 'other': 'image'});
    return '1 $_temp0 missing on $cards cards';
  }

  @override
  String get planCheckContentTitle => 'Rundown content';

  @override
  String get readyUnchecked => 'Content not checked';

  @override
  String readyNoScreens(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cards without slides or media',
      one: '1 card without slides or media',
    );
    return '$_temp0';
  }

  @override
  String get readyPlaceFile => 'File to place';

  @override
  String get readyWaitingFile => 'Waiting for a file';

  @override
  String get readyMissingSong => 'Select a song';

  @override
  String get readyUseSong => 'Use this song';

  @override
  String readyFileAvailable(String file) {
    return 'Add “$file” to the card';
  }

  @override
  String get readyFloor => 'Text does not fit at the minimum size. Split the slide or enlarge the text box.';

  @override
  String get readyMargin => 'Text extends past the safe area.';

  @override
  String readyWrapLine(String line) {
    return '“$line” wraps to the next line.';
  }

  @override
  String get readyContrast => 'The text is hard to read. Change the text color or the background.';

  @override
  String readyVideoFrame(String time) {
    return 'Video background at $time';
  }

  @override
  String readyWrapScreen(String screen, int lines) {
    String _temp0 = intl.Intl.pluralLogic(lines, locale: localeName, other: '$lines lines', one: '1 line');
    return '$screen · $_temp0';
  }

  @override
  String get planCheckContent => 'Check content';

  @override
  String readinessSystemScore(String score) {
    return 'System $score';
  }

  @override
  String get planNewSection => 'New segment';

  @override
  String get planSectionField => 'Segment name';

  @override
  String get planNoteField => 'Stage note';

  @override
  String get planNoteHint => 'Type a reminder for the stage team';

  @override
  String planItems(int n) {
    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: '$n cards', one: '1 card');
    return '$_temp0';
  }

  @override
  String planHelp(String move, String undo, String add) {
    return '$move Move · Delete Remove · $undo Undo · Enter Rename segment or edit note · $add Add result';
  }

  @override
  String planEmpty(String shortcut) {
    return 'Find a song in the library. Select Add or press $shortcut.';
  }

  @override
  String get planPick => 'Select a result or card to preview its slides';

  @override
  String get planArrangement => 'Song order';

  @override
  String planArrangementDefault(String name) {
    return '$name (song default)';
  }

  @override
  String get planEveryGroup => 'Lyric order without repeats';

  @override
  String get planPlays => 'Plays';

  @override
  String get slideSkipped => 'Next skips this slide';

  @override
  String get planPlaysTip => 'Next skips disabled slides. This affects every rundown that uses the song.';

  @override
  String get planDrag => 'Drag to move';

  @override
  String planRemove(String name) {
    return 'Remove $name';
  }

  @override
  String get planLiveItem => 'This card is live. Clear it before removing it.';

  @override
  String get planChanged => 'The rundown changed. Check the card and try again.';

  @override
  String get planRestoreGone => 'Cannot restore this card. Its segment was deleted.';

  @override
  String get planAlreadyRestored => 'This card is already in the rundown';

  @override
  String planRestored(String segment) {
    return 'Card restored to $segment';
  }

  @override
  String planRemoved(String name, String shortcut) {
    return '$name removed. $shortcut brings it back.';
  }

  @override
  String planAdded(String name) {
    return '$name added to the rundown';
  }

  @override
  String get planChecking => 'Checking slides…';

  @override
  String get planCheckingFiles => 'Checking files and library…';

  @override
  String get planFilesClear => 'Files and library items found';

  @override
  String get planCheckNoSlides => 'No slides';

  @override
  String planCheckOk(int slides) {
    String _temp0 = intl.Intl.pluralLogic(slides, locale: localeName, other: '$slides slides', one: '1 slide');
    return '$_temp0 checked. No content issues found.';
  }

  @override
  String planCheckSummary(int slides, String seconds) {
    String _temp0 = intl.Intl.pluralLogic(slides, locale: localeName, other: '$slides slides', one: '1 slide');
    return '$_temp0 checked in $seconds s';
  }

  @override
  String get planCheckFailed => 'Rundown check failed';

  @override
  String get planCheckNoReply => 'No response from the booth';

  @override
  String get planCheckBusy => 'Another check is in progress';

  @override
  String get planCheckOld => 'Rundown changed. Check again.';

  @override
  String planReadinessCount(int clear, int total) {
    String _temp0 = intl.Intl.pluralLogic(total, locale: localeName, other: '$total cards', one: '1 card');
    return '$clear of $_temp0 ready';
  }

  @override
  String planReadinessBlocked(int count) {
    return '$count to fix';
  }

  @override
  String planReadinessReview(int count) {
    return '$count to review';
  }

  @override
  String get planReadinessPrevious => 'Previous check';

  @override
  String get planReadinessUnavailable => 'Rundown status unavailable';

  @override
  String get planScoreLabel => 'Content';

  @override
  String planReadinessScore(int score) {
    return 'Readiness score $score out of 100';
  }

  @override
  String get planReadinessScoreHelp =>
      'Ready cards earn full points and cards for review earn half. Cards with errors earn none.';

  @override
  String get planFindMediaReview => 'Check the lyrics against the new background';

  @override
  String get planRecheck => 'Check again';

  @override
  String get planFindFile => 'Find file…';

  @override
  String planFindItemMedia(String file) {
    return 'The booth computer can’t find “$file”. Check the file location.';
  }

  @override
  String get planFindItemMediaSame => 'The booth computer can’t find this file. Check its location.';

  @override
  String planFindFileFor(String name) {
    return 'Find a file for $name';
  }

  @override
  String planFileRepaired(String name) {
    return 'File updated for $name';
  }

  @override
  String planNdiReady(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count screens have receivers',
      one: '1 screen has a receiver',
    );
    return '$_temp0';
  }

  @override
  String planNdiMissing(String screens) {
    return 'Not connected to a screen: $screens.';
  }

  @override
  String get planNdiUnknown => 'Receiver status is unavailable.';

  @override
  String planSlide(int n) {
    return 'Slide $n';
  }

  @override
  String planFindWrap(String line, String screen, int lines) {
    return '“$line” wraps to the next line on $screen. This slide shows $lines lines.';
  }

  @override
  String planFindSafe(int px, String screen) {
    return 'Text extends $px px outside the safe area on $screen. Edges can be cut off.';
  }

  @override
  String planFindMask(int percent, String prop) {
    return '$prop covers $percent% of the text on the LED wall.';
  }

  @override
  String planFindContrast(int lc, int min) {
    return 'Text contrast is $lc. Large text needs at least $min.';
  }

  @override
  String planFindContrastAt(int lc, String time, int min) {
    return 'At $time, text contrast is $lc. Large text needs at least $min.';
  }

  @override
  String planFindMedia(String file) {
    return 'The booth computer cannot find “$file”. The slide plays without it.';
  }

  @override
  String get planFindMediaList => 'The booth computer cannot find these files. The slides play without them.';

  @override
  String planFindFont(String font) {
    return '$font is missing. The app uses another font and skips the line and contrast checks.';
  }

  @override
  String planFindStageScreen(String layout, String screen) {
    return 'Output missing. Stage layout “$layout” shows $screen instead.';
  }

  @override
  String planFindStageScreenNone(String layout) {
    return 'Output missing. This area on Stage layout “$layout” stays blank.';
  }

  @override
  String planFindSpelling(String before, String after) {
    return '“$before” may be “$after”.';
  }

  @override
  String planFindSpellingUnsure(String text) {
    return 'Check how “$text” is written.';
  }

  @override
  String planFindPronoun(String before, String after) {
    return 'A word for God: “$before” is written “$after” in the church’s rules.';
  }

  @override
  String planFindScripture(String bible) {
    return 'The verse differs from $bible.';
  }

  @override
  String planFindMissing(String name) {
    return '“$name” is not in the library. Next skips it.';
  }

  @override
  String planFindEmpty(String name) {
    return '“$name” has no enabled slides. Next skips it.';
  }

  @override
  String get helpTitle => 'Help';

  @override
  String get helpEmergency => 'Emergency';

  @override
  String get helpAsk => 'Ask';

  @override
  String get helpGuide => 'Guide';

  @override
  String get helpRun => 'Run';

  @override
  String get helpCancel => 'Cancel';

  @override
  String get helpNew => 'New conversation';

  @override
  String get helpClose => 'Press Esc to close Help. The output controls stay active.';

  @override
  String get helpEscCancel => 'Press Esc to cancel the fix. Press Esc again to close Help.';

  @override
  String get helpOutputKeys => 'F1–F6 · Output controls';

  @override
  String get helpAskField => 'Question';

  @override
  String get helpAskHint => 'Ask in English or Indonesian';

  @override
  String get helpAskIntro => 'The assistant uses the guide and the live show. Only Run can apply a proposed change.';

  @override
  String get helpSuggest1 => 'How do I put a Bible verse on screen?';

  @override
  String get helpSuggest2 => 'How do I undo a clear?';

  @override
  String get helpSuggest3 => 'How do I send a Stage message?';

  @override
  String get helpSuggest4 => 'What do the red and green frames mean?';

  @override
  String get helpWriting => 'Writing the answer…';

  @override
  String get helpRewriting => 'Checking the answer…';

  @override
  String get helpNoKeyMac =>
      'The assistant needs an Anthropic key. Ask an administrator to save it in Keychain Access with the name myPresenter and the account anthropic.';

  @override
  String get helpNoKey =>
      'The assistant needs an Anthropic key. Ask an administrator to add “myPresenter/anthropic” in Windows Credential Manager.';

  @override
  String get helpOffline => 'The assistant is offline. You can still use the guide.';

  @override
  String get helpRateLimited =>
      'This computer reached the limit of 20 questions per minute. Wait a minute and try again.';

  @override
  String get helpBusy => 'The assistant is busy. Ask again in a moment.';

  @override
  String get helpKeyRejected => 'Anthropic rejected the key. Ask an administrator to check it.';

  @override
  String get helpFailed => 'The assistant could not answer. Ask again, or read the guide.';

  @override
  String get helpCoreLost => 'The core isn’t responding. Use the guide while the assistant is offline.';

  @override
  String get helpProposal => 'Proposed changes';

  @override
  String get helpProposalNote => 'Select Run to apply these changes';

  @override
  String get helpRestart => 'Applies when myPresenter starts again';

  @override
  String get helpConfirmRemove => 'Remove this card from the rundown?';

  @override
  String get helpRemoveAnyway => 'Remove card';

  @override
  String get helpBlocked => 'Complete the confirmation in Edit first';

  @override
  String get helpReplaced => 'A newer proposal replaced this one';

  @override
  String get helpSettingChanged => 'The audio setting changed. Ask for a new proposal.';

  @override
  String get helpCancelled => 'Canceled. Nothing changed.';

  @override
  String helpRan(String what) {
    return 'Done: $what';
  }

  @override
  String helpNotDone(String why) {
    return 'Not done: $why';
  }

  @override
  String helpActSetLook(String name) {
    return 'Apply preset $name. The screens change immediately.';
  }

  @override
  String helpActStage(String screen, String name) {
    return 'Set $screen to layout $name. Stage changes immediately.';
  }

  @override
  String helpActScripture(String name) {
    return 'Add $name after the live card. Screens stay unchanged.';
  }

  @override
  String helpActAdd(String name, int n) {
    return 'Add $name to the rundown at position $n';
  }

  @override
  String helpActMove(String name, int n) {
    return 'Move $name to position $n in the rundown';
  }

  @override
  String helpActRemove(String name) {
    return 'Remove $name from the rundown';
  }

  @override
  String helpActAccept(String before, String after, String name) {
    return 'Change “$before” to “$after” in $name';
  }

  @override
  String helpActReject(String before, String name) {
    return 'Keep “$before” as typed in $name';
  }

  @override
  String helpActText(int n, String name, String text) {
    return 'Change slide $n of $name to “$text”';
  }

  @override
  String helpActSetting(String setting, String before, String after) {
    return 'Change $setting from $before to $after';
  }

  @override
  String helpActStartTimer(String name) {
    return 'Start timer $name';
  }

  @override
  String helpActResetTimer(String name) {
    return 'Reset timer $name';
  }

  @override
  String helpActMessage(String text) {
    return 'Show “$text” on Stage';
  }

  @override
  String helpActShowSlide(int n, String name) {
    return 'Show slide $n of $name again';
  }

  @override
  String helpActUndo(String name) {
    return 'Undo the last clear. $name starts again from its beginning.';
  }

  @override
  String helpActPrevious(int n, String name) {
    return 'Show the previous slide · $n of $name';
  }

  @override
  String get helpSetGain => 'the output level (dB)';

  @override
  String get helpSetDelay => 'the sound delay (ms)';

  @override
  String get helpSetOutput => 'the audio device';

  @override
  String get helpSetNdi => 'audio on all NDI outputs';

  @override
  String get helpEmergencyIntro => 'What’s wrong?';

  @override
  String get helpOtherSymptoms => 'Other problems';

  @override
  String get helpSymBlack => 'Blank or black screen';

  @override
  String get helpSymLyrics => 'No lyrics on LED or YouTube';

  @override
  String get helpSymSound => 'No sound';

  @override
  String get helpSymWrong => 'Wrong slide on air';

  @override
  String get helpSymStage => 'Stage is blank';

  @override
  String get helpSymFrozen => 'The app does not respond';

  @override
  String get helpSymOther => 'Describe another problem';

  @override
  String get helpWebBooth => 'For a check or a suggested fix, press F9 in the booth app';

  @override
  String get helpWebBlack =>
      'Check the Live slide and the image below the output name. A crossed-out eye means the image is hidden.';

  @override
  String get helpWebLyrics =>
      'In Live, open Display. To check the lyrics, select the Preview icon beside the preset name. A click on the name changes the screens immediately.';

  @override
  String get helpWebSound =>
      'When audio plays, open Audio below the slides to check the track and audio device. If you have a music list, select a track in Live tools → Audio.';

  @override
  String get helpWebWrong =>
      'Press Esc to close Help. In Live, select the card in the rundown. Click the correct slide. If the first click only cues the slide, click it again to show it.';

  @override
  String get helpWebStage =>
      'In Live, check the Stage picture. If the picture is correct, ask the booth operator to check the monitor input.';

  @override
  String get helpWebFrozen =>
      'Check the connection to the booth. Wait for the current slide to appear before you send another command.';

  @override
  String helpWebHidden(String screens) {
    return 'The picture is hidden on $screens. Check the current slide before you use the eye to show it.';
  }

  @override
  String get helpDescribeField => 'Problem';

  @override
  String get helpChecking => 'Checking the show…';

  @override
  String get helpLooking => 'Looking for the cause…';

  @override
  String get helpNoCause => 'No cause found';

  @override
  String get helpPerson => 'Ask the booth operator for help';

  @override
  String helpFixed(String what) {
    return 'Fixed. $what';
  }

  @override
  String get helpStill => 'The problem persists. Check the output again.';

  @override
  String get helpFixChanged => 'The show changed. Select the problem again to check the new state.';

  @override
  String get helpOkSlide => 'The slide is on air again.';

  @override
  String get helpOkLook => 'The screens show slides again.';

  @override
  String helpOkSound(int db) {
    return 'Sound plays: the meter shows $db dB.';
  }

  @override
  String get helpNoSoundYet => 'The meter shows no sound yet. Check the mixer and the cable.';

  @override
  String helpOkStage(String name) {
    return 'Stage shows $name.';
  }

  @override
  String get helpOkGeneric => 'No further issues found.';

  @override
  String helpCoreAnswers(int ms) {
    return 'The core answers in $ms ms. myPresenter responds.';
  }

  @override
  String get helpAskAssistant => 'Ask the assistant';

  @override
  String helpCauseCleared(String name, int n) {
    return 'Slide cleared (F2) · $name, slide $n';
  }

  @override
  String get helpCauseNothing => 'Nothing is on air. Space shows the next slide.';

  @override
  String helpCauseLook(String name, String screens) {
    return 'Preset $name hides slides on $screens.';
  }

  @override
  String helpCauseReceiver(String name) {
    return '$name is not connected to a screen yet. Check the input in vMix.';
  }

  @override
  String get helpCauseNoDevice => 'No audio device selected. Choose one in Settings.';

  @override
  String helpCauseDevice(String name) {
    return '$name is not connected. Connect it again.';
  }

  @override
  String helpCauseGain(int db) {
    return 'The output level is $db dB. That is too low to hear.';
  }

  @override
  String helpCauseAudioCleared(String name) {
    return 'The last clear stopped $name.';
  }

  @override
  String get helpCauseNothingSounding => 'No track and no video sound is on air.';

  @override
  String helpCauseOnAir(String name, int n, String line) {
    return 'On air: $name, slide $n: “$line”.';
  }

  @override
  String helpCauseStageEmpty(String screen, String name) {
    return 'The layout $name on $screen is empty.';
  }

  @override
  String get helpCauseNoStage => 'No Stage output configured. Add one in Outputs.';

  @override
  String helpCauseLayoutCleared(String screen) {
    return '$screen shows no layout.';
  }

  @override
  String get helpGuideSearch => 'Search the guide';

  @override
  String get helpGuideField => 'Guide search';

  @override
  String helpGuideNone(String q) {
    return 'No results for “$q”. Try fewer words.';
  }

  @override
  String helpActAutoLook(String name) {
    return 'Follow slide presets again with $name. Screens change immediately.';
  }

  @override
  String helpActAutoStage(String screen, String name) {
    return 'Set $screen to automatic layout $name. Stage changes immediately.';
  }

  @override
  String get planImport => 'Import presentation…';

  @override
  String get planImportTitle => 'Import PDF or PowerPoint';

  @override
  String get planImportDestination => 'Import saves the slides in Library › Presentations. The screens do not change.';

  @override
  String get planImportFile => 'File';

  @override
  String get planImportFileHint => 'PDF or PowerPoint file path';

  @override
  String get planImportChoose => 'Choose…';

  @override
  String get planImportLibrary => 'Library';

  @override
  String get planImportGo => 'Import';

  @override
  String get planImportClose => 'Close';

  @override
  String get planImporting => 'Importing slides…';

  @override
  String pptxSteps(int pages, int steps, int transitions) {
    return '$pages slides · $steps animation clicks · $transitions transitions';
  }

  @override
  String pptxReviewEffects(String pages) {
    return 'Check the layout and effects on slides $pages. Some effects can look different.';
  }

  @override
  String get pptxEditor => 'Edit PowerPoint';

  @override
  String get pptxText => 'Text and fonts';

  @override
  String get pptxOutput => 'Motion and output';

  @override
  String get pptxAlpha => 'Transparent background on alpha outputs';

  @override
  String get pptxAudience => 'The audience and stage keep the full slide.';

  @override
  String get pptxFade => 'Fade';

  @override
  String get pptxWipe => 'Wipe';

  @override
  String get pptxPush => 'Push';

  @override
  String get pptxSplit => 'Split';

  @override
  String get pptxCircle => 'Circle';

  @override
  String get pptxBlinds => 'Blinds';

  @override
  String get pptxKeep => 'From PowerPoint';

  @override
  String get pptxTransition => 'Slide transition';

  @override
  String get pptxBuild => 'Entrance and exit effects';

  @override
  String get pptxFormat => 'Format object';

  @override
  String get pptxAddRectangle => 'Add rectangle';

  @override
  String get pptxEditWords => 'Edit text';

  @override
  String get pptxMissingMedia => 'Media unavailable. Embed the file in PowerPoint or insert it as a separate card.';

  @override
  String get pptxMissingObject => 'An object could not be shown. Check the source or use a PDF for this slide.';

  @override
  String get pptxDiagram => 'Check the labels and values. The diagram uses a simplified layout.';

  @override
  String get pptxMixed => 'Check line breaks and formatting in this text box.';

  @override
  String get pptxMotionCheck => 'Rehearse the steps. Some effects use simpler timing.';

  @override
  String pptxVideoCount(int videos) {
    String _temp0 = intl.Intl.pluralLogic(videos, locale: localeName, other: '$videos videos', one: '1 video');
    return '$_temp0';
  }

  @override
  String pptxAudioCount(int audio) {
    String _temp0 = intl.Intl.pluralLogic(audio, locale: localeName, other: '$audio audio clips', one: '1 audio clip');
    return '$_temp0';
  }

  @override
  String get pptxEmbeddedHint => 'Use Next for clips that require a click.';

  @override
  String get pptxLayout => 'Layout';

  @override
  String get pptxObject => 'Object';

  @override
  String get pptxChoose => 'Select an object';

  @override
  String get pptxSelect => 'Select an object on the slide or in the list.';

  @override
  String get pptxMove => 'Drag an object to move it. Drag a handle to resize it.';

  @override
  String get pptxKeys => 'Arrows move 1 px. Shift moves 10 px. Ctrl + arrows resize.';

  @override
  String get pptxLinked => 'Keep proportions';

  @override
  String get pptxRestore => 'Restore position and size';

  @override
  String get pptxShape => 'Shape';

  @override
  String get pptxEmpty => 'No editable objects on this slide.';

  @override
  String get pptxFailed => 'Cannot open the objects on this slide. Check the file and try again.';

  @override
  String get pptxType => 'Type text';

  @override
  String get pptxLight => 'White';

  @override
  String get pptxDark => 'Dark';

  @override
  String get pptxDelete => 'Delete object';

  @override
  String get pptxProtected => 'This object is linked to other elements. You cannot delete it here.';

  @override
  String pptxEnterBox(int page) {
    return 'Enter text or delete the empty text box on slide $page.';
  }

  @override
  String get pptxWrite => 'Cannot save. Close PowerPoint and check file permissions.';

  @override
  String get pptxSessionChanged => 'The booth session changed. Copy your edits before you reopen the file.';

  @override
  String get pptxChanged => 'The file changed outside the editor. Open the latest version to edit it.';

  @override
  String get pptxUnsupported => 'Cannot save this change safely. Undo the last change.';

  @override
  String get pptxConflict => 'Saved at the booth. The myPlan file changed. Check the latest attachment.';

  @override
  String get pptxPending => 'Saved at the booth. Waiting for myPlan to confirm.';

  @override
  String get pptxLegacy => 'Saved to this card. The live slide stays the same.';

  @override
  String get pptxDraft => 'Edits update the PPTX in all sessions that use it. The live slide stays the same.';

  @override
  String get pptxSaved => 'PPTX saved. The live slide stays the same.';

  @override
  String get pptxOutside => 'Part of this object is outside the slide.';

  @override
  String get pptxLoading => 'Loading slide objects…';

  @override
  String get pptxImport => 'Import PowerPoint';

  @override
  String get pptxChecking => 'Checking fonts…';

  @override
  String pptxDownloading(String family) {
    return 'Downloading $family…';
  }

  @override
  String get pptxRendering => 'Preparing slides';

  @override
  String pptxRendered(int done, int total) {
    return '$done of $total slides ready';
  }

  @override
  String get pptxSaving => 'Saving presentation…';

  @override
  String planImportedPdf(int count, String file) {
    return '$file · $count slides from PDF';
  }

  @override
  String planImportedPowerPoint(int count, String file) {
    return '$file · $count slides from PowerPoint';
  }

  @override
  String planImportedRenderer(int count, String file) {
    return '$file · $count slides rendered by myPresenter. Compare with the original or use a PDF to preserve the layout.';
  }

  @override
  String planImportFont(String font, String slides) {
    return 'Missing font $font. Slides $slides can look different.';
  }

  @override
  String planImportEmbedded(String fonts) {
    return 'Fonts from the file, used in myPresenter only: $fonts';
  }

  @override
  String planImportFailed(String why) {
    return 'Presentation import failed. $why';
  }

  @override
  String planFindDeckFont(String font, String slides) {
    return 'Missing font $font. Slides $slides can look different.';
  }

  @override
  String planFindMayDiffer(String file) {
    return 'myPresenter rendered “$file”. Check the slides against the original.';
  }

  @override
  String get setGeneral => 'General';

  @override
  String get setAppearance => 'Appearance';

  @override
  String get setOperatorOnly =>
      'These settings affect the operator window only. System accessibility settings stay in effect.';

  @override
  String get setText => 'Minimum text size';

  @override
  String get setSystem => 'System';

  @override
  String get setContrast => 'Increase contrast';

  @override
  String get setMotion => 'Reduce motion';

  @override
  String get setReset => 'Restore defaults';

  @override
  String get setShortcuts => 'Shortcuts';

  @override
  String get setShortcutTitle => 'Keyboard shortcuts';

  @override
  String get setModeToggle => 'Switch between Live and Edit';

  @override
  String get setModeHint => 'When you switch, you keep your draft. The screens stay the same.';

  @override
  String get setModeTab => 'Use Ctrl+Tab to switch between Live and Edit';

  @override
  String get setGuideKeys => 'All shortcuts in Help';

  @override
  String get setOutputKeys => 'Keys that clear live output';

  @override
  String get setStartup => 'Open myPresenter at sign-in';

  @override
  String get setStartupError => 'The sign-in setting did not change. Check Login Items.';

  @override
  String get setStartupApprove => 'Allow myPresenter in Login Items.';

  @override
  String setCheckedAt(String time) {
    return 'Last check · $time';
  }

  @override
  String get setAutoUpdate => 'myPresenter downloads updates in the background. You choose when to restart.';

  @override
  String get setUpdateChannel => 'Update channel';

  @override
  String get setInstalledChannel => 'As installed';

  @override
  String get setBetaHint => 'Beta versions are for tests. Use Stable for services.';

  @override
  String get setVersionInfo => 'Update settings';

  @override
  String get setStable => 'Stable';

  @override
  String get setOutputs => 'Outputs';

  @override
  String get setRemote => 'Remote control';

  @override
  String get setBackups => 'Backups';

  @override
  String get setAutoLooks => 'Automatic presets';

  @override
  String get setHelp => 'Help';

  @override
  String get setUpdates => 'Updates';

  @override
  String get setLoading => 'Loading settings…';

  @override
  String get posterTransition => 'Poster transition';

  @override
  String get posterCut => 'Cut';

  @override
  String get posterFade => 'Dissolve · 0.3 s';

  @override
  String get driveImport => 'Import from Google Drive';

  @override
  String get driveMedia => 'Use a public link to a PNG, JPG, WebP or MP4 file. Allow downloads.';

  @override
  String get driveImage => 'Use a public link to a PNG, JPG or WebP image. Allow downloads.';

  @override
  String get driveVideo => 'Use a public link to an MP4 video. Allow downloads.';

  @override
  String get driveImageLimit => 'Choose a PNG, JPG or WebP image up to 24 MB.';

  @override
  String get driveVideoLimit => 'Choose an MP4 video up to 512 MB.';

  @override
  String get driveMediaLimit => 'Choose a PNG, JPG or WebP image up to 24 MB or an MP4 video up to 512 MB.';

  @override
  String get driveMediaBackground => 'You can find the file in the library when the import finishes.';

  @override
  String get mediaChangeLink => 'Change link';

  @override
  String get mediaFormat => 'Import as';

  @override
  String mediaPageCount(int page, int count) {
    return 'Page $page of $count';
  }

  @override
  String mediaDuration(String seconds) {
    return '$seconds s';
  }

  @override
  String get mediaImportPoster => 'Import poster';

  @override
  String get mediaImportVideo => 'Import video';

  @override
  String get mediaCanvaHelp => 'In Canva, open Share and copy the public view link.';

  @override
  String get mediaShelfEmpty => 'No posters or videos yet';

  @override
  String get canvaMedia => 'Media from Canva';

  @override
  String get canvaPagesCheck => 'Check pages';

  @override
  String get canvaMediaSetup => 'Ask your administrator to enable Canva media on the myPlan server.';

  @override
  String get canvaPoster => 'Poster';

  @override
  String get canvaVideo => 'Video';

  @override
  String get canvaAudioTrack => 'Audio track';

  @override
  String get canvaSilent => 'No audio track';

  @override
  String get canvaNoClip => 'No verified motion. Choose another page or import an MP4.';

  @override
  String get canvaFinalImage => 'JPG · Still image';

  @override
  String get canvaEarlier => 'Previous page';

  @override
  String get canvaLater => 'Next page';

  @override
  String get canvaMediaFailure => 'Could not prepare this page. Check the link or import a JPG or MP4 file.';

  @override
  String get driveLink => 'Google Drive file link';

  @override
  String get driveHint => 'Use a publicly downloadable PDF or PPTX. Google Slides imports as a PDF.';

  @override
  String get driveCheck => 'Checking access and preparing the file…';

  @override
  String get driveReceive => 'Receiving file at the booth';

  @override
  String get driveLinkError => 'Paste the link to one Google Drive file.';

  @override
  String get driveAccess =>
      'In Google Drive, select Share. Set access to Anyone with the link and Viewer. Allow downloads.';

  @override
  String get driveFileError =>
      'Choose a readable PDF or PPTX up to 64 MB. If Google Slides cannot export the file, share a PDF or PPTX instead.';

  @override
  String get driveBusy => 'The server is busy. Try again later.';

  @override
  String get driveChanged => 'The file changed during import. Check the link and try again.';

  @override
  String get driveUnavailable => 'Cannot reach Google Drive. Check the booth connection to myPlan.';

  @override
  String get driveSetup => 'Ask the administrator to enable Google Drive on the myPlan server.';

  @override
  String get studioStreaming => 'Streaming';

  @override
  String get studioStreamOff => 'Stream off';

  @override
  String get studioRecording => 'Recording';

  @override
  String get studioRecordOff => 'Recording off';

  @override
  String get studioRecordPaused => 'Recording paused';

  @override
  String get studioReconnecting => 'Reconnecting…';

  @override
  String get studioNdiActive => 'myPresenter NDI active';

  @override
  String get studioNdiIdle => 'myPresenter NDI idle';

  @override
  String get studioSkipped => 'Skipped frames';

  @override
  String get studioCongestion => 'Congestion';

  @override
  String get setStudioLead => 'Readiness checks these connections. Leave an address blank to skip that check.';

  @override
  String get setStudioVmix => 'vMix API address';

  @override
  String get setStudioVmixError =>
      'Use an HTTP address such as http://127.0.0.1:8088/api. Omit passwords and query parameters.';

  @override
  String get setStudioObs => 'OBS computer';

  @override
  String get setStudioObsError => 'Enter a computer name or IPv4 address. Enter the port separately.';

  @override
  String get setStudioPort => 'WebSocket port';

  @override
  String get setStudioPasswordMac =>
      'If OBS needs a password, save it in Keychain Access with the name myPresenter and the account obs.';

  @override
  String get setStudioPassword =>
      'If OBS requires a password, store it as myPresenter/obs in Windows Credential Manager on this computer';

  @override
  String get setAfterLive => 'Available after the Live session ends.';

  @override
  String get setDiscardTitle => 'Discard pending settings?';

  @override
  String get setDiscardHint => 'The booth will keep its current settings';

  @override
  String get setPending => 'Pending changes';

  @override
  String get setEditing => 'Keep editing';

  @override
  String get frCheckSaving => 'Saving settings…';

  @override
  String get frKeepLibrary => 'Keep this library';

  @override
  String get frKeepLibraryHint => 'To replace the library, open Settings > Import and backups';

  @override
  String get frKeepOutputs => 'Keep current outputs';

  @override
  String get frOutputsReplace =>
      'Use the display assignments from this setup. This replaces the current outputs and can affect display presets.';

  @override
  String get frCheckKept => 'Library unchanged';

  @override
  String get frRoleChange => 'Change outputs';

  @override
  String get frCheckPending => 'Wait for the import to finish before you change the setup';

  @override
  String get healthLocalOnly => 'Use Readiness on the booth computer to apply or undo fixes';

  @override
  String get healthOffline => 'System check unavailable. Reconnect to the booth.';

  @override
  String frRemoveOutput(String name) {
    return 'Remove $name';
  }

  @override
  String get frSaveImport => 'Save and import';

  @override
  String get frSave => 'Save settings';

  @override
  String get frRetrySave => 'Retry save';

  @override
  String get setLibrary => 'Import and backups';

  @override
  String get setRestoring => 'Restoring library…';

  @override
  String get setBackupSettings => 'Backup settings';

  @override
  String get setAllBackups => 'Show all backups';

  @override
  String get setFewerBackups => 'Show latest four';

  @override
  String get setDetails => 'Assistant key and settings file location';

  @override
  String get setTokenTitle => 'Replace the API token?';

  @override
  String get healthHideSteps => 'Hide steps';

  @override
  String get boothEnable => 'Allow remote access';

  @override
  String get setStudio => 'Studio connections';

  @override
  String get setGroupComputer => 'This computer';

  @override
  String get setGroupOperator => 'Operator';

  @override
  String get setWhereMac => 'Settings are in ~/Library/Application Support/myPresenter/settings.json';

  @override
  String get setWhere => 'Saved on this computer in %LOCALAPPDATA%\\myPresenter\\settings.json';

  @override
  String get setLanguage => 'Language';

  @override
  String get setTextSizeMac => 'To change text size, open System Settings > Accessibility > Display > Text size';

  @override
  String get setTextSize => 'To change text size, open Windows Settings > Accessibility > Text size';

  @override
  String get setClick => 'Slide click in Live';

  @override
  String get setClickLive => 'Goes live immediately';

  @override
  String get setClickCue => 'Cue, then Space';

  @override
  String get setJumpLetters => 'Show song sections with letter keys';

  @override
  String get setJumpHint => 'In Live, C shows the next chorus and V shows the next verse immediately';

  @override
  String get setAgain => 'Repeat setup';

  @override
  String get setAgainHint => 'Review the setup. You keep your library and can keep your outputs.';

  @override
  String get setLocked => 'Service in progress. Unlock to edit, then select Apply to change live settings.';

  @override
  String get setUnlock => 'Unlock';

  @override
  String get setApply => 'Apply';

  @override
  String get setDiscard => 'Discard changes';

  @override
  String get setDevice => 'Output device';

  @override
  String get setDeviceDefault => 'Default audio output';

  @override
  String get setDeviceNone => 'No local audio';

  @override
  String setDeviceGone(String name) {
    return '$name (not connected)';
  }

  @override
  String get setChannels => 'Channels';

  @override
  String get setGain => 'Gain (dB)';

  @override
  String get setDelay => 'Delay (ms)';

  @override
  String setRange(String min, String max) {
    return 'Type a number from $min to $max';
  }

  @override
  String get setNdiAudio => 'Send audio over NDI';

  @override
  String get ndiTrademark => 'NDI® is a registered trademark of Vizrt NDI AB.';

  @override
  String get ndiWebsite => 'Open ndi.video in the browser';

  @override
  String get setNdiAudioHint => 'Turn this off if vMix gets audio from the mixer. This prevents duplicate audio.';

  @override
  String get setTestTone => 'Play test sound';

  @override
  String get setTestToneHint =>
      '1 kHz at -18 dBFS for 2 seconds, through the chosen device only. Check the mixer first.';

  @override
  String get setTonePlayed => 'Test sound played';

  @override
  String get setToneNoDevice => 'No audio device available. Select a connected device and try again.';

  @override
  String get setOutputsBody => 'Configure outputs, display presets and Stage layouts in Screens';

  @override
  String get setOpenScreens => 'Open Screens';

  @override
  String get setRemoteBody =>
      'Other apps can control myPresenter through the API. Only apps on other computers need a token.';

  @override
  String get setWho => 'Who can connect';

  @override
  String get setThisComputer => 'This computer only';

  @override
  String get setNetwork => 'Allow local network';

  @override
  String get setAddress => 'API address';

  @override
  String get setToken => 'Token';

  @override
  String get setShowToken => 'Show';

  @override
  String get setHideToken => 'Hide';

  @override
  String get setCopy => 'Copy';

  @override
  String get setNewToken => 'Replace token';

  @override
  String get setNewTokenHint => 'Apps that use the old token will disconnect. Give them the new token to reconnect.';

  @override
  String get setTokenMade => 'Token replaced. Update the token in each connected app.';

  @override
  String get setCopied => 'Token copied';

  @override
  String get setBackupFolder => 'Folder';

  @override
  String get setBackupDefault =>
      'Leave the folder blank to use D:\\mypresenter\\backups. If this computer has no D: drive, backups go next to the library.';

  @override
  String get setBackupKeep => 'Backups kept';

  @override
  String get setBackupWhen => 'myPresenter creates a backup at startup and every night at 00:00';

  @override
  String get setAutoOn => 'Match the preset and Stage layout to the slide';

  @override
  String get setAutoBody =>
      'A slide preset takes priority over the preset in Live. The content default applies when neither is set.';

  @override
  String setAutoFromLibrary(String name) {
    return '$name (from the library)';
  }

  @override
  String get setAutoNone => 'No change';

  @override
  String setAutoPictures(String screen) {
    return 'Pictures and videos on $screen';
  }

  @override
  String setAutoPicturesHint(String screen) {
    return 'Stage layout for $screen when a slide contains only an image or video';
  }

  @override
  String get setHelpKey => 'Assistant key installed';

  @override
  String get setHelpNoKey => 'The assistant needs an Anthropic key.';

  @override
  String get setHelpWhereMac => 'In Keychain Access, save the key with the name myPresenter and the account anthropic.';

  @override
  String get setHelpWhere => 'Store the key as myPresenter/anthropic in Windows Credential Manager';

  @override
  String setVersion(String v) {
    return 'Version $v';
  }

  @override
  String setUpdateReady(String v) {
    return 'Version $v is downloaded and ready to install';
  }

  @override
  String setUpdateError(String why) {
    return 'The last check did not finish: $why';
  }

  @override
  String setNotSaved(String why) {
    return 'Not saved: $why';
  }

  @override
  String get setCoreLost => 'The core isn’t responding. Settings can’t load or save.';

  @override
  String get frTitle => 'Set up this computer';

  @override
  String get frStepLanguage => 'Language and library';

  @override
  String get frStepDisplays => 'Displays';

  @override
  String get frStepOutputs => 'Outputs';

  @override
  String get frStepAudio => 'Audio';

  @override
  String get frStepLibrary => 'Library';

  @override
  String get frStepCheck => 'Summary';

  @override
  String get frTryTip => 'Practice with sample slides. Nothing goes to the room or the stream.';

  @override
  String get frChooseStart => 'Choose a library';

  @override
  String get frRoom => 'Display setup';

  @override
  String get frLocal => 'Operator only';

  @override
  String get frProjector => 'Operator and Audience';

  @override
  String get frTwoScreens => 'Operator, Audience and Stage';

  @override
  String get frLaptop => 'One display detected. Extend the desktop to use a projector.';

  @override
  String get frReserve => 'Keep a display free for the operator';

  @override
  String frOperatorHere(int n) {
    return 'Use display $n for the operator';
  }

  @override
  String get frDisplayTools => 'NDI and frame rate';

  @override
  String get frDisplayRate => 'Frame rate';

  @override
  String get frLocalSummary => 'Ready for practice. Audience, Stage and NDI outputs are off.';

  @override
  String get frFirstService => 'In Live, select Add rundown. Use an outline or add your own segments.';

  @override
  String get frReturnSetup => 'Back to setup';

  @override
  String get frNdiNameError => 'Give each NDI output a different name';

  @override
  String get frWelcome => 'Welcome to myPresenter';

  @override
  String get frWelcomeBody => 'Select a library. Imports include output settings you can change in Edit.';

  @override
  String frStepOf(int n, int total) {
    return 'Step $n of $total';
  }

  @override
  String frBack(String step) {
    return 'Back: $step';
  }

  @override
  String frNext(String step) {
    return 'Next: $step';
  }

  @override
  String get frStart => 'Start myPresenter';

  @override
  String frDisplaysBody(int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'myPresenter found $nString displays.',
      one: 'myPresenter found 1 display.',
    );
    return '$_temp0 Choose what each one is for.';
  }

  @override
  String get frNoDisplays => 'No displays detected. You can still send outputs over NDI.';

  @override
  String frDisplayN(int n) {
    return 'Display $n';
  }

  @override
  String get frMain => 'Primary display';

  @override
  String get frRoleOperator => 'Operator';

  @override
  String get frRoleAudience => 'Audience';

  @override
  String get frRoleStage => 'Stage';

  @override
  String get frRoleUnused => 'Not used';

  @override
  String get frIdentify => 'Identify displays';

  @override
  String get frIdentifyHint => 'Show display numbers for 3 seconds';

  @override
  String get frIdentifyLive => 'Content is live. Clear the outputs before showing display numbers.';

  @override
  String get frNdiYes =>
      'The NDI runtime is installed, so outputs can also go to vMix, OBS or other programs over the network';

  @override
  String get frNdiNo => 'NDI is unavailable on this computer. Check the NDI runtime before you connect the mixer.';

  @override
  String get frAddNdi => 'Add NDI output';

  @override
  String get frMixerRate => 'Mixer frame rate';

  @override
  String get frNoOutputs => 'No outputs yet. Assign a display to Audience or Stage, or add an NDI output.';

  @override
  String get frImportNote => 'An import replaces the output settings';

  @override
  String get frAudioBody => 'Choose where to play music and video sound';

  @override
  String get frToneHint => 'Check the mixer first. The 1 kHz tone lasts 2 seconds.';

  @override
  String get frNdiActive => 'Audio over NDI is on';

  @override
  String get frAudioControls => 'Channels, gain and delay';

  @override
  String get frLibImport => 'Import from ProPresenter';

  @override
  String frLibFound(String path, int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$nString presentations',
      one: '1 presentation',
    );
    return 'Found in $path: $_temp0. Media stays where it is.';
  }

  @override
  String get frLibChoose => 'Choose the ProPresenter folder that contains Libraries. Keep the media in place.';

  @override
  String setImportFolder(String folder) {
    return 'Replace the library with presentations from $folder?';
  }

  @override
  String get setBackupBeside => 'Leave the folder blank to save backups next to the library.';

  @override
  String get frLibNotFound => 'No ProPresenter folder on this computer (Documents\\ProPresenter).';

  @override
  String get frLibTest => 'Use test library';

  @override
  String get frLibTestBody => 'Download a copy of the church library. Your changes stay on this computer.';

  @override
  String get frCheckTestLoading => 'Library download in progress. It continues after startup.';

  @override
  String get frCheckOutputsTest => 'Outputs from the church library. Change them in Edit > Outputs.';

  @override
  String get frLibEmpty => 'Start empty';

  @override
  String get frLibEmptyBody => 'Assign displays, then start with a service outline or build your own in Edit';

  @override
  String get frCheckSaved => 'Settings saved on this computer';

  @override
  String frCheckNotSaved(String why) {
    return 'Settings not saved: $why';
  }

  @override
  String frCheckOutputs(int n, String names) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: '$nString outputs', one: '1 output');
    return '$_temp0: $names';
  }

  @override
  String get frCheckNoOutputs => 'No outputs. Add one in Edit > Outputs.';

  @override
  String get frCheckOutputsPP => 'Outputs from ProPresenter. Change them in Edit > Outputs.';

  @override
  String frCheckTone(String device) {
    return 'Audio: $device. Test sound played.';
  }

  @override
  String frCheckNoTone(String device) {
    return 'Audio: $device. No test sound played yet.';
  }

  @override
  String get frCheckImporting => 'ProPresenter import in progress. It continues after startup.';

  @override
  String frCheckImported(int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$nString presentations imported',
      one: '1 presentation imported',
    );
    return 'Library: $_temp0';
  }

  @override
  String frCheckImportFailed(String why) {
    return 'Library: not imported. $why';
  }

  @override
  String get frCheckEmpty => 'Library: empty';

  @override
  String get frCheckLocal => 'Only this computer can use the API';

  @override
  String get frCheckNetwork => 'Other computers can use the API with a token';

  @override
  String get frApiSettings => 'Manage API access';

  @override
  String get frApiSettingsTip =>
      'Manage API access. Closes setup and opens Local API in Settings. Access does not change.';

  @override
  String get frFinishHint => 'myPresenter backs up the library each night';

  @override
  String get scrDefaultsLive => 'Service in progress. Changes save immediately.';

  @override
  String get scrDefaultsUnlock => 'Unlock defaults';

  @override
  String get scrDefaultsSave => 'Changes save immediately';

  @override
  String get scrStageSyncHint => 'Choosing a preset also selects the matching Stage layout, if available';

  @override
  String get scrPresetLive => 'This preset is live. Saving updates the screens that use it immediately.';

  @override
  String get scrPresetLater => 'This preset is not live. Saved changes appear the next time you use it.';

  @override
  String get scrPresetUnlock => 'Unlock preset';

  @override
  String get scrEmpty => 'Add an output to choose a destination';

  @override
  String get scrLayoutLive =>
      'Apply saves all pending changes. Screens that use the changed settings update immediately.';

  @override
  String get scrLocked => 'Service in progress. Apply updates the screens immediately.';

  @override
  String get scrUnlock => 'Unlock outputs';

  @override
  String scrPending(int n) {
    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: '$n pending changes', one: '1 pending change');
    return '$_temp0';
  }

  @override
  String get scrApplied => 'Applied. The screens show the change now.';

  @override
  String get scrOutputs => 'Outputs';

  @override
  String get scrScreen => 'Screen';

  @override
  String get scrKind => 'Kind';

  @override
  String get scrDestination => 'Destination';

  @override
  String get scrFormat => 'Format';

  @override
  String get scrAlpha => 'Alpha';

  @override
  String get scrStatus => 'Status';

  @override
  String get scrTally => 'Tally from vMix';

  @override
  String get scrDisplay => 'Display';

  @override
  String get scrNotSent => 'Not sent';

  @override
  String scrSending(String receivers) {
    return 'Sending · $receivers';
  }

  @override
  String scrMonitorOn(int n) {
    return 'Monitor $n connected';
  }

  @override
  String get scrMonitorOff => 'Monitor not connected';

  @override
  String get scrTallyNone => 'Not reported';

  @override
  String get scrAlphaNone => 'None';

  @override
  String get scrAlphaStraight => 'Straight';

  @override
  String get scrAlphaPremultiplied => 'Premultiplied';

  @override
  String get scrKey => 'For a video switcher';

  @override
  String get scrKeyOff => 'Off';

  @override
  String get scrKeyBlack => 'Lyrics on black';

  @override
  String get scrKeyGreen => 'Lyrics on green';

  @override
  String get scrKeyHint =>
      'The switcher puts the camera in place of this colour. Backgrounds do not show on this output.';

  @override
  String get scrKeyFill => 'Key and fill';

  @override
  String get scrKeyFillHint =>
      'The card sends the lyrics on one SDI connector and their key on the other. On an ATEM, enable “Pre Multiplied Key”. Backgrounds do not show on this output.';

  @override
  String get scrSdiOff => 'SDI card not connected';

  @override
  String scrSdiSignal(String signal) {
    return 'SDI signal: $signal';
  }

  @override
  String get scrSdiMissing =>
      'Connect the card and install Desktop Video from Blackmagic, or choose a different destination.';

  @override
  String get scrSdiBusy => 'Another program uses this card. Close that program.';

  @override
  String get scrSdiFormat =>
      'The card cannot send this size at this frame rate. Choose a different size or frame rate.';

  @override
  String get scrSdiNoKey => 'This card has only one connector. Choose lyrics on black or green.';

  @override
  String get scrAddDisplay => 'Add display output';

  @override
  String get scrAddOutput => 'Add output';

  @override
  String get scrPresentationScreen => 'Audience';

  @override
  String get scrOutputApplied => 'Outputs updated';

  @override
  String get scrRestore => 'Review the previous settings. Select Apply to restore them.';

  @override
  String get scrAssign => 'Use Display presets to change the layout';

  @override
  String get scrLocalOnly => 'Preview this output in Edit. Choose a destination to send it.';

  @override
  String get scrPrimaryWarning => 'This output can cover the operator window on your main display.';

  @override
  String get scrDraft => 'Unsaved';

  @override
  String get scrOutputUndo => 'Undo restores a draft. Apply changes the outputs.';

  @override
  String get scrOmtLimit => 'OMT supports up to 3840 × 2160';

  @override
  String get scrWidthStep => 'Use a multiple of 4';

  @override
  String get scrRole => 'Output type';

  @override
  String get scrReconnect => 'Connect the monitor or choose a different destination.';

  @override
  String get scrNameRequired => 'Enter a screen name';

  @override
  String get scrDuplicate => 'Another screen uses this name.';

  @override
  String get scrNoDestination => 'Preview only';

  @override
  String get scrRemoveOutput => 'Remove output';

  @override
  String get scrAdvancedOutput => 'Advanced settings';

  @override
  String get scrPixelWidth => 'Width (px)';

  @override
  String get scrPixelHeight => 'Height (px)';

  @override
  String scrDimensionRange(int max) {
    return 'Enter a value from 16 to $max';
  }

  @override
  String get scrRemove => 'Remove';

  @override
  String get scrName => 'Name';

  @override
  String get scrMonitor => 'Monitor';

  @override
  String get scrSize => 'Resolution';

  @override
  String get scrIsStage => 'Stage';

  @override
  String get scrLooks => 'Display presets';

  @override
  String get scrLooksBody => 'Choose layers for each output';

  @override
  String get scrSlides => 'Slide';

  @override
  String get scrBackground => 'Background';

  @override
  String get scrMessages => 'Messages';

  @override
  String get scrAnnouncements => 'Announcements';

  @override
  String get scrLiveVideo => 'Live video';

  @override
  String get scrThemed => 'A theme slide restyles this screen\'s slides (a lower third, for example)';

  @override
  String get scrTextBehind => 'Behind lyric text';

  @override
  String get scrBackdropSlide => 'Follow the slide';

  @override
  String get scrBackdropSoften => 'Softened background';

  @override
  String get scrEntrance => 'Text animation';

  @override
  String get scrEntranceNone => 'Use the slide transition';

  @override
  String get scrEntranceFade => 'Fade';

  @override
  String get scrEntranceRise => 'Rise';

  @override
  String get scrEntranceLines => 'Line by line';

  @override
  String get scrEntranceWords => 'Word by word';

  @override
  String get scrEntranceCharacters => 'Character by character';

  @override
  String get scrEntrancePreview => 'Preview animation';

  @override
  String get scrEntranceDuration => 'Duration (s)';

  @override
  String get scrEntranceOrder => 'Direction';

  @override
  String get scrEntranceStart => 'From start';

  @override
  String get scrEntranceCenter => 'From center';

  @override
  String get scrEntranceEnd => 'From end';

  @override
  String get scrEntranceAfter => 'After entry';

  @override
  String get scrEntranceStill => 'Still';

  @override
  String get scrEntranceGrow => 'Grow';

  @override
  String get scrEntranceShrink => 'Shrink';

  @override
  String get scrEntranceUp => 'Move up';

  @override
  String get scrEntranceDown => 'Move down';

  @override
  String get scrEntranceAmount => 'Intensity';

  @override
  String get scrEntranceSubtle => 'Subtle';

  @override
  String get scrEntranceStandard => 'Moderate';

  @override
  String get scrEntranceDramatic => 'Strong';

  @override
  String get scrEntranceReset => 'Reset duration and motion';

  @override
  String get scrEntranceDefault => 'Use as the default for all lyrics';

  @override
  String get scrEntranceInherit => 'Song default';

  @override
  String get scrEntranceOff => 'No text animation';

  @override
  String get scrEntranceMore => 'Direction and motion';

  @override
  String get lyricsLibraryScope => 'Library lyrics';

  @override
  String get lyricsSharedScope => 'Lyrics for all cards';

  @override
  String get lyricSourceName => 'Song title in the library';

  @override
  String get lyricSourceHint => 'Changes here apply to every use of this song';

  @override
  String get lyricNotInOrder => 'This part is outside the song order';

  @override
  String get scrLookBackground => 'Default background';

  @override
  String get scrLookBackgroundHint => 'Appears if no background is on air. Press F3 to clear it.';

  @override
  String get scrNone => 'None';

  @override
  String get scrRename => 'Rename';

  @override
  String get scrNewName => 'New name';

  @override
  String get scrRenameHint => 'Slides that use this preset follow the new name';

  @override
  String get scrStageRenameHint => 'Slides, Stage outputs and automatic settings follow the new name';

  @override
  String scrNameTaken(String name) {
    return 'A preset named “$name” already exists.';
  }

  @override
  String scrStageNameTaken(String name) {
    return 'Stage layout $name already exists. Choose another name.';
  }

  @override
  String get scrStageLayouts => 'Stage layouts';

  @override
  String get scrStartLayout => 'Layout at start';

  @override
  String get scrNoLooks => 'No display presets in this library';

  @override
  String get healthTitle => 'System health';

  @override
  String get healthChecking => 'Checking';

  @override
  String get healthNothing => 'Nothing to fix';

  @override
  String healthCount(int n) {
    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: '$n issues', one: '1 issue');
    return '$_temp0';
  }

  @override
  String healthApplySafe(int n) {
    return 'Apply safe fixes ($n)';
  }

  @override
  String get healthApplySafeTip => 'Safe fixes keep live outputs and the stream unchanged';

  @override
  String get healthCheckAgain => 'Recheck system';

  @override
  String healthCheckedAt(String time) {
    return 'Checked at $time';
  }

  @override
  String healthSetRate(String app, String rate) {
    return 'Set $app to $rate FPS';
  }

  @override
  String healthSwitchSource(String app) {
    return 'Switch $app source';
  }

  @override
  String healthNotCheckedCount(int n) {
    return 'Not checked ($n)';
  }

  @override
  String get healthCheckUnavailable => 'myPresenter cannot read this check result.';

  @override
  String get healthUndoIfAvailable => 'If you can reverse the fix, Undo appears.';

  @override
  String get healthApply => 'Apply fix';

  @override
  String get healthSteps => 'Show steps';

  @override
  String get healthFixed => 'Fixed';

  @override
  String healthPreviousFinding(String title) {
    return 'Before the fix\n“$title”';
  }

  @override
  String healthFixedFrameRate(String actual, String expected) {
    return 'The frame rate changed from $actual FPS to $expected FPS';
  }

  @override
  String healthFixedAt(String time) {
    return 'Applied at $time';
  }

  @override
  String get healthWaitObs => 'Approved. The fix starts when OBS stops streaming and recording.';

  @override
  String get healthWaitVmix => 'Approved. The fix starts when this vMix input goes off air.';

  @override
  String get healthWaitLive => 'Approved. The fix starts when Live ends and nothing is on air.';

  @override
  String healthFailed(String why) {
    return 'Not fixed: $why';
  }

  @override
  String get healthRestartObs => 'Saved in OBS. It applies when OBS starts again.';

  @override
  String get healthCritical => 'Critical';

  @override
  String get healthWarning => 'Warning';

  @override
  String get healthSuggestion => 'Suggestion';

  @override
  String healthStreamAdvice(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n OBS streaming suggestions',
      one: '1 OBS streaming suggestion',
    );
    return '$_temp0';
  }

  @override
  String get healthStreamScope =>
      'These settings are from the saved OBS profile. They have no effect on the LED wall or the system score.';

  @override
  String healthProfileAudio(String actual, String expected) {
    return 'Saved OBS profile $actual kHz · NDI audio $expected kHz';
  }

  @override
  String healthProfileColor(String actual, String expected) {
    return 'Saved OBS profile $actual · Stream $expected';
  }

  @override
  String healthProfileEncoder(String actual) {
    return 'The OBS profile uses the CPU for streaming ($actual).';
  }

  @override
  String get healthProfileEncoderSteps =>
      'In OBS, open Settings > Output.\nCheck the available video encoders.\nIf NVIDIA NVENC H.264 is available, test it before the service.';

  @override
  String healthNotSetUp(String app) {
    return '$app: not set up';
  }

  @override
  String healthNoAnswer(String app) {
    return '$app: no answer';
  }

  @override
  String healthNoReport(String why) {
    return 'Check failed. $why';
  }

  @override
  String get healthNetwork => 'Network';

  @override
  String healthSavedProfile(String rate) {
    return 'Saved OBS profile · $rate FPS';
  }

  @override
  String healthProfileRate(String actual, String expected) {
    return 'The saved OBS profile uses $actual FPS. myPresenter sends $expected FPS.';
  }

  @override
  String healthProfileMaster(String actual, String expected) {
    return 'Saved OBS profile $actual FPS · vMix $expected FPS';
  }

  @override
  String get healthProfileRateEffect => 'If you use this profile, moving text and video can stutter.';

  @override
  String healthProfileRateSteps(String expected) {
    return 'In OBS, open Settings > Video.\nSet the frame rate to $expected FPS.\nSelect OK.';
  }

  @override
  String healthKeyframe(String actual, String expected) {
    return 'The OBS keyframe interval is $actual s. YouTube recommends $expected s.';
  }

  @override
  String get healthKeyframeEffect => 'The interval affects streaming. It does not change the delay on the LED wall.';

  @override
  String healthKeyframeSteps(String expected) {
    return 'In OBS, open Settings > Output.\nSelect Streaming.\nSet Keyframe Interval to $expected s.\nSelect OK.';
  }

  @override
  String healthFrameRate(String actual, String expected) {
    return 'OBS runs at $actual FPS. The vMix setting is $expected FPS.';
  }

  @override
  String get healthFrameRateEffect =>
      'OBS repeats or drops a frame at intervals. Moving lyrics and video can stutter on the stream.';

  @override
  String healthFrameRateFix(String expected) {
    return 'Set OBS to $expected FPS, the same as vMix';
  }

  @override
  String healthFrameRateOwn(String actual, String expected) {
    return 'myPresenter sends $actual FPS. The vMix setting is $expected FPS.';
  }

  @override
  String get healthFrameRateOwnEffect =>
      'vMix repeats or skips frames. Lyrics can stutter on the LED wall and the stream.';

  @override
  String healthFrameRateOwnFix(String expected) {
    return 'Set myPresenter outputs to $expected FPS. The change takes effect immediately.';
  }

  @override
  String get healthFrameRateVmix =>
      'Can’t read the vMix frame rate. Match myPresenter and OBS to Master Frame Rate in vMix Settings > Display.';

  @override
  String healthResolution(String subject, String actual, String expected) {
    return 'The OBS canvas is $actual. $subject sends $expected.';
  }

  @override
  String get healthResolutionEffect => 'OBS scales the picture. Lyrics on the stream are less sharp.';

  @override
  String healthResolutionSteps(String expected) {
    return 'In OBS, open Settings, then Video.\nSet Base (Canvas) Resolution to $expected.\nSelect OK.\nCheck each scene. Sources can move when the canvas changes.';
  }

  @override
  String healthResolutionVmix(String subject, String actual, String expected) {
    return '$subject sends $actual. vMix runs at $expected.';
  }

  @override
  String get healthResolutionVmixEffect => 'vMix scales the picture. Lyrics on the LED wall are less sharp.';

  @override
  String healthResolutionVmixSteps(String subject, String expected) {
    return 'In Edit, open Outputs.\nSelect $subject.\nSet Resolution to $expected. For other resolutions, enter the width and height in Advanced settings.\nSelect Apply. The output changes immediately.';
  }

  @override
  String healthBandwidth(String subject, String actual) {
    return 'The OBS source $subject receives NDI at $actual bandwidth.';
  }

  @override
  String get healthBandwidthEffect => 'OBS gets a small preview picture. Lyrics on the stream are blurred.';

  @override
  String healthBandwidthFix(String expected) {
    return 'Set its bandwidth to $expected';
  }

  @override
  String healthSourceObs(String subject, String actual) {
    return 'OBS receives $actual in $subject. It does not receive myPresenter.';
  }

  @override
  String get healthSourceObsEffect => 'myPresenter\'s slides do not reach the stream.';

  @override
  String healthSourceVmix(String subject, String actual) {
    return 'vMix receives $actual in input $subject. It does not receive myPresenter.';
  }

  @override
  String get healthSourceVmixEffect => 'myPresenter\'s slides do not reach the LED wall.';

  @override
  String healthSourceFix(String expected) {
    return 'Switch to $expected. Do this when myPresenter replaces ProPresenter.';
  }

  @override
  String healthLatency(String subject, String actual) {
    return 'The OBS source $subject uses latency mode $actual.';
  }

  @override
  String get healthLatencyEffect => 'With a small buffer, the picture can stutter when the network is busy.';

  @override
  String healthSync(String subject, String actual) {
    return 'The OBS source $subject uses sync $actual.';
  }

  @override
  String get healthSyncEffect =>
      'Lyrics can come early or late against the other pictures. myPresenter sends its frame clock for Source Timing.';

  @override
  String healthSetTo(String expected) {
    return 'Use $expected';
  }

  @override
  String healthEncoder(String actual) {
    return 'OBS encodes the stream on the processor ($actual).';
  }

  @override
  String get healthEncoderEffect => 'The processor can fall behind. Then OBS skips frames and the stream stutters.';

  @override
  String healthEncoderSteps(String expected) {
    return 'Install NVIDIA Studio driver $expected or later on the OBS computer.\nRestart the computer.\nIn OBS, open Settings > Output.\nSet Video Encoder to NVIDIA NVENC H.264.\nSelect OK.';
  }

  @override
  String healthEncoderUnknown(String expected) {
    return 'NVENC status unknown. If Help > Log Files > View Current Log in OBS shows “NVENC” and “outdated_driver”, install NVIDIA driver $expected or later.';
  }

  @override
  String healthBitrate(String actual, String expected) {
    return 'OBS bitrate is $actual Mbit/s. YouTube recommends $expected Mbit/s for this picture size and frame rate.';
  }

  @override
  String get healthBitrateEffect => 'Fast movement and small text can look blocky on YouTube.';

  @override
  String healthBitrateFix(String expected, String upload) {
    return 'Set the video bitrate to $expected Mbit/s. First make sure that the upload speed is $upload Mbit/s or more.';
  }

  @override
  String healthBitrateSteps(String upload, String kbps) {
    return 'Make sure that the upload speed is $upload Mbit/s or more.\nIn OBS, open Settings, then Output.\nSet Bitrate to $kbps kbps.\nSelect OK.';
  }

  @override
  String healthBitrateUnknown(String expected) {
    return 'myPresenter measures bitrate while OBS streams with Advanced output settings. YouTube recommends $expected Mbit/s.';
  }

  @override
  String healthKeyframeUnknown(String expected) {
    return 'OBS doesn’t report the keyframe interval. YouTube recommends $expected s, and OBS uses 2 s in Simple mode with YouTube selected.';
  }

  @override
  String healthRateObs(String actual, String expected) {
    return 'OBS mixes sound at $actual kHz. NDI sound is $expected kHz.';
  }

  @override
  String get healthRateObsEffect => 'OBS converts all sound. This adds a small delay and can lower the quality.';

  @override
  String healthRateObsFix(String expected) {
    return 'Set OBS to $expected kHz. OBS uses it after it starts again.';
  }

  @override
  String healthRateVmix(String actual, String expected) {
    return 'vMix mixes sound at $actual kHz. myPresenter sends $expected kHz.';
  }

  @override
  String get healthRateVmixEffect =>
      'vMix converts the sound of myPresenter. This adds a small delay and can lower the quality.';

  @override
  String healthRateVmixSteps(String hz) {
    return 'In vMix, open Settings.\nSet the audio sample rate to $hz Hz.\nSelect OK.';
  }

  @override
  String healthRateOwn(String subject, String actual) {
    return '$subject uses $actual kHz.';
  }

  @override
  String healthRateOwnEffect(String expected) {
    return 'The computer converts the $expected kHz audio from myPresenter.';
  }

  @override
  String healthRateOwnStepsMac(String subject, String hz) {
    return 'Open Audio MIDI Setup.\nSelect $subject.\nSet Format to $hz Hz.';
  }

  @override
  String healthRateOwnSteps(String subject, String hz) {
    return 'Open Windows Settings, then System, then Sound.\nSelect $subject.\nSet Format to $hz Hz.';
  }

  @override
  String healthColourObs(String actual, String expected) {
    return 'OBS uses color $actual. The stream needs $expected.';
  }

  @override
  String healthColourSource(String subject, String actual, String expected) {
    return 'The OBS source $subject reads NDI as $actual. myPresenter sends $expected.';
  }

  @override
  String get healthColourEffect => 'Colors and blacks on YouTube can look wrong.';

  @override
  String healthSkipped(String actual) {
    return 'OBS skipped $actual% of the stream frames in the last minute.';
  }

  @override
  String get healthSkippedEffect => 'The stream stutters.';

  @override
  String get healthSkippedSteps =>
      'Check CPU usage in OBS.\nIf usage is high, use the NVIDIA encoder.\nYou can also select a faster Encoder Preset or decrease the bitrate.';

  @override
  String healthCongestion(String actual) {
    return 'The upload is too slow for the stream. Congestion is $actual%.';
  }

  @override
  String get healthCongestionEffect => 'OBS drops frames. Viewers see the stream stutter.';

  @override
  String get healthCongestionSteps =>
      'Stop other uploads on the church network.\nConnect the OBS computer with a cable, not Wi-Fi.\nIf it continues, set a lower bitrate.';

  @override
  String get healthBooth => 'Computer performance';

  @override
  String get healthDetails => 'Technical details';

  @override
  String get healthDetailsTip =>
      'Technical details. Shows the connections, the load on the computer and what the check cannot read. Select again to hide them.';

  @override
  String healthLinkDetail(String subject, String actual) {
    return '$subject: $actual Mbit/s. NDI needs about 125 Mbit/s for each 1080p screen.';
  }

  @override
  String healthAlphaDetail(String subject) {
    return '$subject: alpha is off. vMix and OBS use alpha to key the text.';
  }

  @override
  String get healthDisplays => 'Displays';

  @override
  String get healthDisplayLimit => 'The computer reports the connection status. Check the picture on each screen.';

  @override
  String get healthDisplayFailed => 'Output unavailable';

  @override
  String healthDisplayMissing(String screen) {
    return 'The monitor for $screen is disconnected';
  }

  @override
  String healthDisplayWindow(String screen) {
    return 'Could not open the output for $screen';
  }

  @override
  String get healthDisplayEffect =>
      'The selected monitor has no picture from myPresenter. The output assignment stays the same.';

  @override
  String get healthDisplaySteps =>
      'Make sure the projector or monitor is on.\nCheck the cable and input.\nWait for the computer to detect the display.\nCheck the picture on the screen.';

  @override
  String get healthDisplayWindowSteps =>
      'Check the display settings on this computer.\nWhen the service is over, restart myPresenter.\nCheck the picture on the screen.';

  @override
  String healthSdi(String screen) {
    return 'No SDI picture for $screen';
  }

  @override
  String get healthSdiEffect =>
      'The video switcher gets no picture from this output. The output assignment stays the same.';

  @override
  String get healthSdiCardSteps =>
      'Check the cable of the SDI card.\nInstall Desktop Video from Blackmagic and restart the computer.\nCheck the picture on the switcher.';

  @override
  String get healthSdiBusySteps =>
      'Close the program that uses the card, for example OBS or Media Express.\nCheck the picture on the switcher.';

  @override
  String get healthSdiFormatSteps =>
      'Open Outputs and select this output.\nSelect a size and a frame rate that the card can send.\nSelect Apply.\nCheck the picture on the switcher.';

  @override
  String get healthSdiKeySteps =>
      'Open Outputs and select this output.\nAt “For a video switcher”, select lyrics on black or green.\nSelect Apply.\nCheck the picture on the switcher.';

  @override
  String get healthGraphics => 'Graphics';

  @override
  String get healthProcessor => 'Software rendering';

  @override
  String get healthGpuReady => 'Hardware video decoding available';

  @override
  String get healthGpuInactive => 'Hardware video decoding inactive';

  @override
  String healthGraphicsCache(String size) {
    return 'Image and layer cache · $size MiB';
  }

  @override
  String get healthFrameTime => 'Frame time';

  @override
  String healthFrameP99(String work, String budget) {
    return '99% of frames within $work ms · target $budget ms';
  }

  @override
  String healthFrameCount(String frames, String missed) {
    return '$frames processed · $missed skipped';
  }

  @override
  String get healthFrameTip => 'Time in myPresenter, excluding the mixer and display';

  @override
  String get healthProfileSource => 'Saved OBS profile';

  @override
  String get healthRates => 'Frame rate';

  @override
  String healthAppRate(String app, String rate) {
    return '$app $rate FPS';
  }

  @override
  String healthSavedRates(String rates) {
    return 'From settings · $rates';
  }

  @override
  String healthInputRate(String actual, String expected) {
    return 'OBS runs at $actual FPS. The active myPresenter input sends $expected FPS.';
  }

  @override
  String get healthInputEffect => 'Moving lyrics and video can stutter in OBS.';

  @override
  String get healthInputSteps =>
      'Before the event, check the screen frame rate in myPresenter.\nIn OBS, open Settings > Video.\nIf both applications use the same video path, match their frame rates before rehearsal.';

  @override
  String healthFramePeak(String peak) {
    return 'Slowest frame $peak ms';
  }

  @override
  String healthFrameReadback(String peak, String copy) {
    return 'Slowest frame $peak ms, including $copy ms to read the picture from the GPU.';
  }

  @override
  String get healthRenderTitle => 'OBS rendering';

  @override
  String healthRenderCount(String missed, String total, String seconds) {
    return '$missed of $total frames missed in $seconds seconds';
  }

  @override
  String healthRenderLag(String actual) {
    return 'OBS could not render $actual% of frames in time.';
  }

  @override
  String get healthRenderEffect => 'The LED picture can stutter even when streaming is off.';

  @override
  String get healthRenderSteps =>
      'In OBS, open View > Stats.\nCheck Frames missed due to rendering lag.\nDuring rehearsal, decrease the number of active video sources one at a time.\nCheck the picture on the destination screen again.';

  @override
  String get healthDecoding => 'Active video';

  @override
  String healthDecodeCounts(String fast, String cpu) {
    return 'GPU × $fast  ·  CPU × $cpu';
  }

  @override
  String get healthDecodeNone => 'No video playing';

  @override
  String healthDecodeError(String count) {
    return 'Playback failures · $count';
  }

  @override
  String get healthDevice => 'Local audio';

  @override
  String get healthDeviceActive => 'Audio device active';

  @override
  String get healthDeviceOff => 'Output off';

  @override
  String get healthDeviceOpening => 'Connecting…';

  @override
  String get healthDeviceMissing => 'Audio device unavailable';

  @override
  String healthRestored(String when) {
    return 'The library is from the backup of $when';
  }

  @override
  String get healthRestoredEffect => 'The library file was damaged. Changes after that time are missing.';

  @override
  String get healthRestoredSteps => 'Check the rundown for this service.\nCheck the drive of the booth computer.';

  @override
  String get healthNoBackup => 'The library has no new backup';

  @override
  String get healthNoBackupEffect => 'myPresenter could not write to the backup folder at startup.';

  @override
  String get healthNoBackupSteps =>
      'Connect the backup drive to the booth computer.\nIn Settings > Import and backups, check the backup folder.\nStart myPresenter again on the booth computer.';

  @override
  String get healthBackupFolder => 'Backup folder settings';

  @override
  String get healthBackupFolderTip =>
      'Backup folder settings. Shows the folder for saved backups. The files do not change.';

  @override
  String get healthBackupSync => 'Cloud backup settings';

  @override
  String get healthBackupSyncTip =>
      'Cloud backup settings. Shows the cloud backup status and settings. The files do not change.';

  @override
  String get healthBackupBooth => 'On the booth computer, open Settings > Import and backups.';

  @override
  String get healthFirewall => 'Windows Firewall can block connections to myPresenter';

  @override
  String get healthFirewallEffect =>
      'Receivers on other computers, such as vMix and OBS, may not connect. The speaker’s laptop connects through the internet instead of this network, with a little more delay.';

  @override
  String get healthFirewallFix =>
      'Add a Windows Firewall rule for private networks. Windows asks for administrator approval.';

  @override
  String get healthRenderer => 'The CPU is rendering the screens';

  @override
  String get healthRendererEffect => 'The computer can skip frames when you play a video.';

  @override
  String get healthRendererSteps =>
      'Check the graphics driver on the booth computer.\nBefore the service, restart myPresenter with the dedicated GPU.';

  @override
  String get healthSlowFrames => 'The computer needs more time per frame';

  @override
  String healthSlowEffect(String actual, String expected) {
    return '99% of frames took up to $actual ms against a target of $expected ms. Video may stutter.';
  }

  @override
  String get healthSlowSteps => 'Close unused apps on the booth computer.\nCheck again after 10 seconds.';

  @override
  String get healthDeviceEffect => 'The selected device cannot play sound. Audio on network outputs is separate.';

  @override
  String get healthDeviceSteps =>
      'Check the audio cable and device.\nIn Settings, check the audio output.\nBefore the service, play a test sound.';

  @override
  String get healthUnheard => 'Sound plays, but no output device is selected';

  @override
  String get healthUnheardEffect => 'People hear nothing from the booth computer.';

  @override
  String get healthUnheardSteps =>
      'On the booth computer, open Settings, then Audio.\nSelect an output device.\nPlay the test sound.';

  @override
  String get audioSettings => 'Audio settings';

  @override
  String get audioSettingsTip =>
      'Audio settings. Opens Settings on the Audio page. The screens and the sound do not change.';

  @override
  String get healthDecodeEffect => 'The image can freeze or disappear.';

  @override
  String get healthDecodeSteps =>
      'Check the current video and its background.\nTry a local copy of the file.\nReplace the file if it still fails.';

  @override
  String get healthRenderStalled => 'No render data for 5 seconds';

  @override
  String get healthRenderStalledEffect => 'The screens can freeze. The last measurements are out of date.';

  @override
  String get healthRenderStalledSteps =>
      'Look at the physical screens.\nCheck the booth computer.\nCheck again when the picture moves.';

  @override
  String healthNoReceiver(String subject, String expected) {
    return 'Nobody receives $subject. $expected uses it.';
  }

  @override
  String healthNoReceiverEffect(String expected) {
    return '$expected shows nothing from myPresenter.';
  }

  @override
  String get healthNoReceiverSteps =>
      'In vMix or OBS, select the NDI source again.\nMake sure that both computers are on the same network.\nMake sure that the firewall on each computer allows NDI.';

  @override
  String healthAlpha(String subject) {
    return 'On $subject, lyrics without a background show on a black box.';
  }

  @override
  String healthAlphaEffect(String subject, String expected) {
    return 'Presets $expected have no background, but $subject does not send a transparent background.';
  }

  @override
  String healthAlphaFix(String subject) {
    return 'Send a transparent background on $subject';
  }

  @override
  String healthLink(String actual) {
    return 'The network of this computer is slow ($actual Mbit/s).';
  }

  @override
  String get healthLinkEffect => 'Pictures in vMix or OBS can stop or stutter.';

  @override
  String get healthLinkStepsMac =>
      'Connect a Cat 6 cable to a gigabit switch port.\nOpen System Settings > Network > Ethernet.\nSelect Details, then Hardware.\nCheck the link speed.';

  @override
  String get healthLinkSteps =>
      'Connect a Cat 6 cable to a gigabit switch port.\nIn Windows, open Settings > Network & internet > Ethernet.\nCheck the link speed.';

  @override
  String get healthObsDown => 'myPresenter cannot reach OBS.';

  @override
  String healthObsDownEffect(String actual) {
    return 'OBS is not checked, so problems on the stream stay hidden. Reason: $actual';
  }

  @override
  String get healthObsDownSteps =>
      'Start OBS on the streaming computer.\nOpen Tools > WebSocket Server Settings.\nSelect Enable WebSocket server.\nCheck the port.\nAsk the administrator to save the OBS password here if required.';

  @override
  String get healthVmixDown => 'myPresenter cannot reach vMix.';

  @override
  String healthVmixDownEffect(String actual) {
    return 'vMix is not checked. Reason: $actual';
  }

  @override
  String get healthVmixDownSteps =>
      'Start vMix.\nIn vMix, open Settings, then Web Controller.\nTurn on Web Controller. Use port 8088.\nSelect OK.';

  @override
  String get restartToUpdate => 'Restart to update';

  @override
  String updateReady(String version) {
    return 'myPresenter $version is ready. All outputs stop during restart.';
  }

  @override
  String get closeTitle => 'Close myPresenter?';

  @override
  String closeBody(String screens) {
    return 'The outputs stop: $screens. vMix and other receivers show black.';
  }

  @override
  String get keepRunning => 'Keep running';

  @override
  String get closeAndStop => 'Close and stop outputs';

  @override
  String get setCheckUpdates => 'Check for updates';

  @override
  String get olderBooth => 'Older booth';

  @override
  String get olderBoothHint =>
      'The Live timer and End Live need myPresenter 0.4.6 or later. On the booth computer, open Settings → Updates.';

  @override
  String get closeLiveBody => 'Closing myPresenter ends Live and stops all outputs. Your rundown progress stays saved.';

  @override
  String get closeLiveNow => 'End Live and close';

  @override
  String get restartLiveBody => 'Restarting ends Live and stops all outputs. Your rundown progress stays saved.';

  @override
  String updateDownloading(int percent) {
    return 'Downloading $percent%';
  }

  @override
  String get updateVerifying => 'Verifying update…';

  @override
  String get updateCheckFailed => 'Update check failed';

  @override
  String get setChecking => 'Checking for updates…';

  @override
  String get setUpToDate => 'myPresenter is up to date';

  @override
  String get restartTitle => 'Restart to update?';

  @override
  String get updateChanged => 'Restart canceled. Check Live.';

  @override
  String get installingUpdate => 'Installing update…';

  @override
  String get restartBody => 'All outputs stop during restart. Select the next cue when myPresenter opens again.';

  @override
  String get restartNow => 'Restart now';

  @override
  String get scrFrameRate => 'Frame rate for all outputs';

  @override
  String get scrFrameRateHint => 'Match the video mixer. Videos in progress keep their timing.';

  @override
  String get scrRenameNdi => 'After renaming, select the new NDI source in vMix or OBS';

  @override
  String scrNdiSource(String name) {
    return 'NDI source: $name';
  }

  @override
  String get scrChangeNote => 'Apply changes only to the outputs you edited';

  @override
  String get setImport => 'Import';

  @override
  String setImportTitle(int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$nString presentations',
      one: '1 presentation',
    );
    return 'Replace the library with $_temp0 from ProPresenter?';
  }

  @override
  String setRestoreTitle(String date) {
    return 'Replace the library with the backup from $date?';
  }

  @override
  String get setImportBody =>
      'myPresenter saves a backup of the current library first. The current slide stays on air.';

  @override
  String get setImporting => 'Importing from ProPresenter. A large library takes about a minute.';

  @override
  String setImported(int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$nString presentations imported.',
      one: '1 presentation imported.',
    );
    return '$_temp0 The library before it is saved as a backup.';
  }

  @override
  String get setBackupList => 'Saved backups';

  @override
  String get setBackupNone => 'No backups in this folder yet';

  @override
  String get setRestore => 'Restore library';

  @override
  String get setLibraryUnconfirmed => 'The booth did not confirm the change. Check the library before you try again.';

  @override
  String setRestored(int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'Restored: $nString presentations.',
      one: 'Restored: 1 presentation.',
    );
    return '$_temp0 The library before it is saved as a backup.';
  }

  @override
  String edArchived(int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    return 'Archived ($nString)';
  }

  @override
  String get edLook => 'Preset';

  @override
  String get edStageLayout => 'Stage layout';

  @override
  String get edUnlocked => 'Unlocked. Select Apply to update the screens.';

  @override
  String get edLockAgain => 'Lock again';

  @override
  String get edNoPending => 'No changes waiting';

  @override
  String edAppliedOnAir(String names) {
    return '$names applied. The screens show it now.';
  }

  @override
  String edAppliedLater(String names) {
    return '$names applied. It shows the next time a slide uses it.';
  }

  @override
  String edApplyUndone(String names) {
    return 'Restored $names';
  }

  @override
  String get edEditUndone => 'Change undone';

  @override
  String get edDiscarded => 'Changes discarded';

  @override
  String get edWaits => 'Select Apply to update outputs';

  @override
  String edUsedBy(int n, int p) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);
    final intl.NumberFormat pNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String pString = pNumberFormat.format(p);

    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: '$nString slides', one: '1 slide');
    String _temp1 = intl.Intl.pluralLogic(
      p,
      locale: localeName,
      other: '$pString presentations',
      one: '1 presentation',
    );
    return 'Used by $_temp0 in $_temp1';
  }

  @override
  String edOwn(int n, String name) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: '$nString slides', one: '1 slide');
    return '“$name” was selected directly on $_temp0.';
  }

  @override
  String edAuto(int n, String kind) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: '$nString slides use', one: '1 slide uses');
    return '$_temp0 the default preset for $kind.';
  }

  @override
  String get edArchivedNote => 'No slides in the library use this preset.';

  @override
  String get edOnAirApply => 'Apply updates live screens immediately. Undo restores the previous settings.';

  @override
  String edNotOnAir(String name) {
    return 'After Apply, changes appear the next time a slide uses $name.';
  }

  @override
  String get edAudience => 'Audience';

  @override
  String edKeyedOver(String top, String below) {
    return '$top keyed over $below';
  }

  @override
  String edOver(String top, String below) {
    return '$top over $below';
  }

  @override
  String get edLowerThird => 'Lower third';

  @override
  String get edLowerThirdSub => 'Keyed over the camera';

  @override
  String get edStageGroup => 'Stage';

  @override
  String get edKeyed => 'keyed';

  @override
  String get edText => 'Text';

  @override
  String get edAsDesigned => 'Use slide style';

  @override
  String get edOneStyle => 'Use preset style';

  @override
  String edStylesToday(int n, int s, int p) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);
    final intl.NumberFormat sNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String sString = sNumberFormat.format(s);
    final intl.NumberFormat pNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String pString = pNumberFormat.format(p);

    String _temp0 = intl.Intl.pluralLogic(p, locale: localeName, other: '$pString positions', one: '1 position');
    return '$nString slides in the library use $sString text styles in $_temp0';
  }

  @override
  String get edRestyled => 'Styled by preset';

  @override
  String get edNoSlides => 'No slides on this screen';

  @override
  String edStagePair(String name, String kind) {
    return 'Stage layout $name for $kind';
  }

  @override
  String get edStageNone => 'The Stage layout follows the slide type';

  @override
  String get edEditStage => 'Edit Stage layout';

  @override
  String edKeepsOwn(String name) {
    return 'Stage layout · $name';
  }

  @override
  String get edPreview => 'Preview';

  @override
  String get edPreviewOnly => 'Select Apply to update the screens';

  @override
  String get edNow => 'Saved';

  @override
  String get edWithChanges => 'Draft';

  @override
  String get edSafe => 'Safe area';

  @override
  String get edMask => 'LED mask';

  @override
  String get edOff => 'Off';

  @override
  String get edSample => 'Sample';

  @override
  String get edTypical => 'From library';

  @override
  String get edLongest => 'Longest line';

  @override
  String get edMost => 'Most lines';

  @override
  String edSlideOf(int i, int n) {
    final intl.NumberFormat iNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String iString = iNumberFormat.format(i);
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    return 'slide $iString of $nString';
  }

  @override
  String edChars(int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    return '$nString characters in one line';
  }

  @override
  String edLinesN(int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    return '$nString lines';
  }

  @override
  String get edPrevSample => 'Previous sample';

  @override
  String get edNextSample => 'Next sample';

  @override
  String edStyleOn(String screen) {
    return 'Style on $screen';
  }

  @override
  String get edElText => 'Text';

  @override
  String get edElRef => 'Reference';

  @override
  String get edElVerse => 'Verse';

  @override
  String get edElBand => 'Band picture';

  @override
  String get edFont => 'Font';

  @override
  String get edEnterNumber => 'Enter a number';

  @override
  String get edSize => 'Size';

  @override
  String get edCaps => 'Capitals';

  @override
  String get edColour => 'Color';

  @override
  String get edOutline => 'Outline';

  @override
  String get edBand => 'Band';

  @override
  String get edBandNone => 'None';

  @override
  String get edBandSoft => 'Soft';

  @override
  String get edBandSolid => 'Solid';

  @override
  String get edOpacity => 'Opacity';

  @override
  String get edPosition => 'Position';

  @override
  String get edLyricPosition => 'Lyric position';

  @override
  String get edUsePresetStyle => 'Use preset text style';

  @override
  String get edLyricsHidden => 'Lyrics are hidden on this screen';

  @override
  String get edCustomPosition => 'Custom position';

  @override
  String get edDragLyrics => 'Drag the text box in the preview';

  @override
  String get edPLower => 'Lower third';

  @override
  String get edPCentre => 'Center';

  @override
  String get edPTop => 'Top';

  @override
  String edLinesFit(int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    return '$nString lines fit';
  }

  @override
  String get edReplace => 'Replace…';

  @override
  String get edRemove => 'Remove';

  @override
  String get edFile => 'File';

  @override
  String edCut(int n, int total, String look) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);
    final intl.NumberFormat totalNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Text exceeds this box on $nString of $totalString $look slides.';
  }

  @override
  String edWraps(int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    return 'Text wraps on $nString more slides.';
  }

  @override
  String edAllFit(String look) {
    return 'Every $look slide fits';
  }

  @override
  String get edFitNote => 'Measured with the fonts on this computer';

  @override
  String get edNotInstalled => 'Font unavailable. Another font replaces it.';

  @override
  String edMissingTag(String font) {
    return '$font (missing)';
  }

  @override
  String edStageUse(String kind, int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    return 'Automatic Stage layout for $kind ($nString slides)';
  }

  @override
  String edStageUnsent(String screen) {
    return '$screen has no destination.';
  }

  @override
  String get edStageNoUse => 'No Stage output uses this layout automatically';

  @override
  String get edOnStageApply => 'Apply updates Stage immediately. Undo restores the previous layout.';

  @override
  String get edStageNotOn => 'After Apply, Stage shows the changes the next time it uses this layout.';

  @override
  String edStageSaved(String names) {
    return '$names saved. Stage shows the changes the next time it uses this layout.';
  }

  @override
  String get edSeenOn => 'Seen on';

  @override
  String edSeenScreen(String name, int w, int h) {
    final intl.NumberFormat wNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String wString = wNumberFormat.format(w);
    final intl.NumberFormat hNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String hString = hNumberFormat.format(h);

    return '$name · $wString × $hString';
  }

  @override
  String edSeenLayout(int w, int h) {
    final intl.NumberFormat wNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String wString = wNumberFormat.format(w);
    final intl.NumberFormat hNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String hString = hNumberFormat.format(h);

    return 'Layout · $wString × $hString';
  }

  @override
  String edStretch(String name, int x, int y, int t) {
    final intl.NumberFormat xNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String xString = xNumberFormat.format(x);
    final intl.NumberFormat yNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String yString = yNumberFormat.format(y);
    final intl.NumberFormat tNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String tString = tNumberFormat.format(t);

    return 'On $name, boxes scale to $xString% width and $yString% height. Text scales to $tString%.';
  }

  @override
  String edAsShown(String name, int w, int h) {
    final intl.NumberFormat wNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String wString = wNumberFormat.format(w);
    final intl.NumberFormat hNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String hString = hNumberFormat.format(h);

    return 'Placed as $name shows it: $wString × $hString';
  }

  @override
  String edDeleted(String name) {
    return '$name deleted';
  }

  @override
  String get edAdd => 'Add';

  @override
  String get edACur => 'Current slide text';

  @override
  String get edANext => 'Next slide text';

  @override
  String get edACurPic => 'Current slide picture';

  @override
  String get edANextPic => 'Next slide picture';

  @override
  String edATimer(String name) {
    return 'Timer: $name';
  }

  @override
  String get edAClock => 'Clock';

  @override
  String get edAMsg => 'Stage message';

  @override
  String edAOut(String name) {
    return 'Output: $name';
  }

  @override
  String get edALabel => 'Label';

  @override
  String edALabelText(String text) {
    return 'Label: $text';
  }

  @override
  String edAOther(String name) {
    return 'Not shown: $name';
  }

  @override
  String get edAlL => 'Align left';

  @override
  String get edAlC => 'Center horizontally';

  @override
  String get edAlR => 'Align right';

  @override
  String get edAlT => 'Align top';

  @override
  String get edAlM => 'Center vertically';

  @override
  String get edAlB => 'Align bottom';

  @override
  String get alignElement => 'Align element';

  @override
  String get alignElementMenuTip =>
      'Align element. Lists positions in the safe area of the slide. Press Esc to close without moving the element.';

  @override
  String get alignStageElementMenuTip =>
      'Align element. Lists positions on the full Stage screen. Press Esc to close without moving the element.';

  @override
  String alignElementTip(String name) {
    return '$name. Moves the selected element to this position. Ctrl+Z restores its previous position.';
  }

  @override
  String get edFwd => 'Bring forward';

  @override
  String get edBack => 'Send backward';

  @override
  String get edDel => 'Delete';

  @override
  String get edElements => 'Elements';

  @override
  String get edFrontFirst => 'Front first';

  @override
  String get edShows => 'Shows';

  @override
  String get edFit => 'Fit';

  @override
  String get edFitGrow => 'Shrink and grow to fit';

  @override
  String get edFitShrink => 'Shrink to fit';

  @override
  String get edFitFixed => 'Fixed size';

  @override
  String edOnProjector(String name, int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    return 'On the $name: $nString px';
  }

  @override
  String get edSampleMsg => 'Sample message';

  @override
  String edFallback(String name) {
    return 'The imported output is unavailable. Showing $name.';
  }

  @override
  String get edLabelText => 'Label text';

  @override
  String get edAlign => 'Alignment';

  @override
  String get edValign => 'Vertical';

  @override
  String get edSavedAsYouGo => 'Slide edits save automatically for all cards that use this content';

  @override
  String edSlideN(int i, int n) {
    final intl.NumberFormat iNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String iString = iNumberFormat.format(i);
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    return 'Slide $iString of $nString';
  }

  @override
  String get edAddText => 'Text';

  @override
  String get edAddPic => 'Picture';

  @override
  String get edNewText => 'New text';

  @override
  String get edOnAirSlide => 'Screens update after each word or drop, or 1 second after the last arrow key.';

  @override
  String edChosenHere(String name) {
    return '$name, chosen on this slide';
  }

  @override
  String edUseAuto(String name) {
    return 'Use default preset “$name”';
  }

  @override
  String edAutoNow(String name) {
    return 'Automatic · $name';
  }

  @override
  String edOnScreens(String name) {
    return 'Preview of the “$name” preset';
  }

  @override
  String edThemedOn(String screen, String name) {
    return 'Edit $name to change this text style on $screen for all matching slides';
  }

  @override
  String edSameBox(int n, String p) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$nString other slides in $p have the same text box.',
      one: 'The other slide in $p has the same text box.',
    );
    return '$_temp0';
  }

  @override
  String get edSameChange => 'Apply to matching slides';

  @override
  String edSameDone(int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'Changed on $nString more slides',
      one: 'Changed on 1 more slide',
    );
    return '$_temp0';
  }

  @override
  String edSafeWarn(int px) {
    final intl.NumberFormat pxNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String pxString = pxNumberFormat.format(px);

    return 'Text extends $pxString px beyond the safe area. Some screens may cut it off.';
  }

  @override
  String edMaskWarn(String mask) {
    return 'Part of this text sits where $mask darkens the LED wall.';
  }

  @override
  String get edTextBox => 'Text box';

  @override
  String get edPicture => 'Picture';

  @override
  String get edEnterEdit => 'Enter edits the text, Esc stops';

  @override
  String get edKeysCanvas =>
      'Arrows move the selected box, Shift for 10 px, Ctrl to resize. Alt while dragging: no snapping. F1–F6 still clear the screens.';

  @override
  String get edTyping => 'Typing in the text box. Esc gives the keys back to the canvas.';

  @override
  String get edNothingSel => 'Select an element on the canvas or in the list';

  @override
  String edCanvasLabel(int w, int h) {
    final intl.NumberFormat wNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String wString = wNumberFormat.format(w);
    final intl.NumberFormat hNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String hString = hNumberFormat.format(h);

    return 'Canvas, $wString by $hString. Press Tab to select the next element. Use arrow keys to move it.';
  }

  @override
  String get edNoPicture => 'Picture file not found';

  @override
  String get edChoosePicture => 'Picture file path';

  @override
  String get edLeft => 'Left';

  @override
  String get edCentre => 'Center';

  @override
  String get edRight => 'Right';

  @override
  String get edTop => 'Top';

  @override
  String get edMiddle => 'Middle';

  @override
  String get edBottom => 'Bottom';

  @override
  String get modeLive => 'Live';

  @override
  String get modeEdit => 'Edit';

  @override
  String get modeTabs => 'Live or Edit';

  @override
  String get modeLiveTip => 'Show cards on the screens or clear them';

  @override
  String get modeEditTip => 'Edit the rundown, lyrics, media and screens';

  @override
  String get searchTip => 'Find content, menus and actions';

  @override
  String get keysTypeShort => 'Typing\nEsc to exit';

  @override
  String get editSavedLine => 'Saved. Changes appear in Live.';

  @override
  String get rundown => 'Rundown';

  @override
  String get noRundown => 'No rundown yet';

  @override
  String get rundownPickTip => 'Select a rundown without going live';

  @override
  String get serviceMap => 'Service map';

  @override
  String get segmentOnAir => 'Current segment';

  @override
  String get segmentLastKnown => 'Last confirmed segment';

  @override
  String segmentNext(String name) {
    return 'Next segment: $name';
  }

  @override
  String get segmentUntitled => 'Cards';

  @override
  String segmentTip(String name) {
    return 'View $name in the rundown without going live';
  }

  @override
  String get segmentDone => 'Done';

  @override
  String get segmentNow => 'now';

  @override
  String get segmentAhead => 'still to come';

  @override
  String get itemDone => 'done';

  @override
  String stripLeft(String value) {
    return '$value min left';
  }

  @override
  String stripOver(String value) {
    return '$value min over';
  }

  @override
  String stripStart(String time) {
    return 'Starts at about $time';
  }

  @override
  String stripSpent(String value) {
    return 'Took $value min';
  }

  @override
  String get runSheet => 'Service timing';

  @override
  String get runSchedule => 'Plan card durations';

  @override
  String get runCardTimes => 'Planned card durations';

  @override
  String get runTimingTip => 'Enter minutes or mm:ss. These times only affect the finish estimate in Live.';

  @override
  String get runDurationError => 'Enter 0 to 1440 minutes, or a time such as 2:30.';

  @override
  String runElapsed(String value) {
    return '$value elapsed';
  }

  @override
  String runBudget(String elapsed, String planned) {
    return '$elapsed of $planned';
  }

  @override
  String runPlanned(String time) {
    return 'Planned · $time';
  }

  @override
  String runFinishShort(String time) {
    return 'Est. finish $time';
  }

  @override
  String runFinish(String time) {
    return 'Est. finish $time';
  }

  @override
  String runDeadline(String time) {
    return 'Target $time';
  }

  @override
  String runLate(String value) {
    return '$value late';
  }

  @override
  String runEarly(String value) {
    return '$value early';
  }

  @override
  String get runOnTime => 'On time';

  @override
  String runAfter(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n segments left',
      one: '1 segment left',
      zero: 'Last segment',
    );
    return '$_temp0';
  }

  @override
  String runMissing(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n cards need a duration for the estimate.',
      one: '1 card needs a duration for the estimate.',
    );
    return '$_temp0';
  }

  @override
  String runMissingShort(int n) {
    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: '$n missing', one: '1 missing');
    return '$_temp0';
  }

  @override
  String get runEstimateOnly => 'Only the estimate for this card changes. Playback and timers stay the same.';

  @override
  String get runExtend => 'Add 15 min';

  @override
  String get runUntil => 'Time left (minutes)';

  @override
  String get runApply => 'Set time left';

  @override
  String get runUpdate => 'Update estimate';

  @override
  String get runReset => 'Use planned duration';

  @override
  String get runClear => 'Remove estimate';

  @override
  String get runChanged => 'The live card changed. Check the timing again.';

  @override
  String get runOmit => 'Skip this segment';

  @override
  String get runOmitCard => 'Skip this card';

  @override
  String get runOmitVideo => 'Skip this video';

  @override
  String get runRestore => 'Restore segment';

  @override
  String get runRestoreCard => 'Restore card';

  @override
  String get runOmitted => 'Skipped';

  @override
  String get runScope => 'For this service only';

  @override
  String get runGoNext => 'End this segment…';

  @override
  String get runGoCard => 'Skip playing video…';

  @override
  String runTake(String name) {
    return 'Show $name now';
  }

  @override
  String get runReviewTake => 'Cue this card first. Press Space when you’re ready to show it.';

  @override
  String get runAfterTake => 'This card will immediately replace the one on air';

  @override
  String get runReview => 'Next segments';

  @override
  String get runPrepare => 'Cue for Space';

  @override
  String get runReturn => 'Back to service timing';

  @override
  String get runSaveDurations => 'Save durations';

  @override
  String runNextDay(String time) {
    return '$time (+1 day)';
  }

  @override
  String get orderAfterLive => 'After live section';

  @override
  String get orderAtEnd => 'End of song';

  @override
  String get orderAddTwo => 'Repeat twice more';

  @override
  String get orderInsertNext => 'Add after the live section';

  @override
  String serviceToday(int n) {
    return 'Service $n today';
  }

  @override
  String get startOver => 'Start again';

  @override
  String get startOverShort => 'Start again';

  @override
  String get startOverTip => 'Reset progress, timers and Stage messages';

  @override
  String get startOverTitle => 'Start the service again?';

  @override
  String get startOverBody =>
      'The current slide stays on air. Restarting resets timers and progress, restores skipped cards and clears the Stage message.';

  @override
  String get keepGoing => 'Keep going';

  @override
  String get kindVideo => 'Video';

  @override
  String get kindPicture => 'Picture';

  @override
  String get tileSize => 'Slide preview size';

  @override
  String get tileMedium => 'Medium previews';

  @override
  String slideNumber(int n) {
    return 'slide $n';
  }

  @override
  String get onAir => 'On air';

  @override
  String get screenAudience => 'Audience';

  @override
  String get screenBroadcast => 'Broadcast';

  @override
  String get screenStage => 'Stage';

  @override
  String asOnAir(String name) {
    return '$name as it is on air';
  }

  @override
  String get arrangement => 'Arrangement';

  @override
  String groupOnAir(String name) {
    return '$name: on air';
  }

  @override
  String get clickJumps => 'Jump to this position';

  @override
  String get countdown => 'Countdown';

  @override
  String get left => 'left';

  @override
  String get untilVideoEnds => 'When the video ends';

  @override
  String thenSpaceSends(String name) {
    return 'Then Space sends $name';
  }

  @override
  String get layerEmpty => 'Nothing to clear.';

  @override
  String get serviceStrip => 'Service strip';

  @override
  String get display => 'Display';

  @override
  String displayTipAuto(String name, String keys) {
    return 'Preset from card · $name ($keys)';
  }

  @override
  String displayTipPicked(String name, String keys) {
    return '$name until the next card ($keys)';
  }

  @override
  String get displayMeta => 'Apply preset now';

  @override
  String presetAuto(String name) {
    return 'Use the card’s display settings ($name)';
  }

  @override
  String get presetAutoTip => 'Use the live card’s layout';

  @override
  String presetTip(String name) {
    return 'Apply $name until the next card';
  }

  @override
  String get none => 'none';

  @override
  String get psWordsOverBackground => 'words over the background';

  @override
  String get psWordsOnBlack => 'words on black';

  @override
  String get psBackgroundOnly => 'the background only';

  @override
  String get psAudienceOff => 'no content on Audience';

  @override
  String get psStreamBand => 'a band at the bottom of the stream';

  @override
  String get psStreamSame => 'the same words on the stream';

  @override
  String get psStreamNothing => 'nothing on the stream';

  @override
  String psStage(String name) {
    return '$name on Stage';
  }

  @override
  String get stageOnlyRow => 'Change Stage layout';

  @override
  String get stageFollows => 'Follow preset';

  @override
  String get stageFollowsTip => 'Use the Stage layout from the preset';

  @override
  String stageOnlyTip(String name) {
    return 'Apply $name only to this Stage output';
  }

  @override
  String messageTipOff(String key) {
    return 'Send a Stage message ($key)';
  }

  @override
  String messageTipOn(String text) {
    return 'Stage message · $text';
  }

  @override
  String get messageMeta => 'Only Stage shows this message';

  @override
  String messageMetaOn(String name) {
    return 'Only on $name';
  }

  @override
  String get chipSendsTip => 'Show on Stage';

  @override
  String get timer => 'Timer';

  @override
  String get timerTipOff => 'Open timers';

  @override
  String timerTipOn(String text) {
    return 'Timer · $text';
  }

  @override
  String get timerMeta => 'Stage';

  @override
  String get timerRunning => 'Running';

  @override
  String get timerReady => 'Ready';

  @override
  String get timerOver => 'Over time';

  @override
  String resetTip(String name) {
    return 'Reset $name to its start';
  }

  @override
  String get audioTipOff => 'Play music';

  @override
  String get audioTipOn => 'Music and audio levels';

  @override
  String get audioMeta => 'Music and video';

  @override
  String get deviceMissingShort => 'No device';

  @override
  String get videoSoundShort => 'Video sound';

  @override
  String musicList(String name, int n) {
    return 'Music: $name, $n tracks';
  }

  @override
  String get chooseMusic => 'Select playlist';

  @override
  String get playFirst => 'Play first track';

  @override
  String propOffTip(String name) {
    return 'Clear $name from the live output';
  }

  @override
  String get videoAgain => 'Restart video';

  @override
  String videoOf(int a, int b) {
    return 'video $a of $b';
  }

  @override
  String get dayMon => 'Monday';

  @override
  String get dayTue => 'Tuesday';

  @override
  String get dayWed => 'Wednesday';

  @override
  String get dayThu => 'Thursday';

  @override
  String get dayFri => 'Friday';

  @override
  String get daySat => 'Saturday';

  @override
  String get daySun => 'Sunday';

  @override
  String get newTemplateName => 'Add template';

  @override
  String get newRundown => 'Add rundown';

  @override
  String get newRundownTip => 'Start empty or use a template';

  @override
  String get rundowns => 'Rundowns';

  @override
  String fromTemplateNamed(String name) {
    return 'from $name';
  }

  @override
  String get templates => 'Templates';

  @override
  String get newTemplateTip => 'Add template';

  @override
  String templateMeta(int n, int m) {
    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: '$n segments', one: '1 segment');
    String _temp1 = intl.Intl.pluralLogic(m, locale: localeName, other: '$m cards', one: '1 card');
    return '$_temp0 · $_temp1';
  }

  @override
  String get displayPresets => 'Display presets';

  @override
  String get outputs => 'Outputs';

  @override
  String get archive => 'ProPresenter archive';

  @override
  String get templateHead => 'Template · Changes affect linked rundowns';

  @override
  String get archiveHead => 'ProPresenter · Read only';

  @override
  String get rundownHead => 'Changes appear in Live';

  @override
  String get fromTemplate => 'From template';

  @override
  String get fromTemplateTip => 'This card belongs to the template';

  @override
  String removeCardTip(String shortcut, String earlier, String later) {
    return 'Delete removes the card and $shortcut restores it. Use $earlier or $later to move it.';
  }

  @override
  String removeNamed(String name) {
    return 'Remove $name';
  }

  @override
  String get dropDecks => 'Add presentation';

  @override
  String get dropAnnouncements => 'Add media';

  @override
  String get dropSongs => 'Add a song or reading';

  @override
  String get nothingOnAir => 'Nothing on air';

  @override
  String get readOnlyAudience => 'Audience preview';

  @override
  String get slidesSentInLive => 'Press F12 to return to Live';

  @override
  String get inspectorFromPlan => 'From myPlan';

  @override
  String inspectorDestination(String name) {
    return 'Destination · $name';
  }

  @override
  String planReview(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cards to review',
      one: '1 card to review',
    );
    return 'myPlan · $_temp0';
  }

  @override
  String get planMarkReviewed => 'Mark as reviewed';

  @override
  String get fileSyncQueue => 'File sync';

  @override
  String get fileSyncDown => 'To booth';

  @override
  String get fileSyncUp => 'To myPlan';

  @override
  String get fileSyncQueued => 'Queued';

  @override
  String get fileSyncRetry => 'Waiting to retry';

  @override
  String get fileSyncWaiting => 'Waiting for connection';

  @override
  String get fileSyncPaused => 'Paused during Live';

  @override
  String get fileSyncChecking => 'Checking file';

  @override
  String get fileSyncPlacing => 'Preparing card';

  @override
  String get fileSyncSelected => 'myPlan will fill this card automatically.';

  @override
  String get fileSyncReserved => 'myPlan is filling this card. You can edit other cards.';

  @override
  String get planReviewed => 'Reviewed';

  @override
  String get planReviewLocal => 'Mark as reviewed for this session';

  @override
  String get planReviewAgain => 'Mark for review again';

  @override
  String get inspectorOptions => 'Card settings';

  @override
  String get inspectorAppearance => 'Card appearance';

  @override
  String inspectorFollow(String time) {
    return 'Use segment timing · $time';
  }

  @override
  String get inspectorResetLayout => 'This removes the custom layout from this card. Other cards stay the same.';

  @override
  String get inspectorTiming => 'Slide timing';

  @override
  String get inspectorPresetScope => 'Saving this preset changes every card that uses it';

  @override
  String get inspectorPreviewUnavailable => 'Preview unavailable';

  @override
  String get inspectorItem => 'Card details';

  @override
  String get inspectorLibrary => 'Library';

  @override
  String get inspectorLibraryTip => 'Add content to the rundown';

  @override
  String get inspectorEditHint => 'Select a card in the rundown to edit it';

  @override
  String get inspectorEmpty => 'Select a card in the rundown';

  @override
  String inSegment(String name) {
    return 'in $name';
  }

  @override
  String get editInTemplate => 'Edit in template';

  @override
  String get asAudienceShows => 'Card preview';

  @override
  String get thePicture => 'the picture';

  @override
  String firstSlideOn(String name) {
    return '$name · First slide on Audience';
  }

  @override
  String get change => 'Change';

  @override
  String get changeDisplayTip => 'Open preset';

  @override
  String get background => 'Background';

  @override
  String get backgroundNoneMedia => 'None · Full screen';

  @override
  String get backgroundNone => 'None';

  @override
  String get inLive => 'In Live';

  @override
  String inLiveSentence(String name) {
    return 'In $name. Select the card in Live to show it.';
  }

  @override
  String get slidesTitle => 'Slides';

  @override
  String get libraryHint => 'Search library';

  @override
  String get libraryImportFile => 'Import file…';

  @override
  String get libraryAddsTo => 'Add to the end of the segment without going live';

  @override
  String get importDeck => 'Import PDF or PowerPoint…';

  @override
  String get add => 'Add';

  @override
  String get addTip => 'Add to the rundown without going live';

  @override
  String get displayPreset => 'Display preset';

  @override
  String get stageKeepsOwn => 'Layout unchanged';

  @override
  String get presetApplyLine => 'Select Apply to update the screens';

  @override
  String get editLyricsAction => 'Edit lyrics';

  @override
  String get editSlidesAction => 'Edit slides';

  @override
  String get addMedia => 'Add media…';

  @override
  String get addMediaTitle => 'Add media';

  @override
  String get replace => 'Replace';

  @override
  String get replaceMediaTip => 'Replace media on this card. Live stays unchanged.';

  @override
  String get replaceBackgroundTip => 'Replace this background on all slides that use it in this song';

  @override
  String get addSegment => 'Add segment';

  @override
  String get newSegmentName => 'New segment';

  @override
  String get segmentAdded => 'Segment added';

  @override
  String get segmentUndoChanged => 'Segments changed. Check the order before editing.';

  @override
  String get segmentName => 'Segment name';

  @override
  String get rdRenameCard => 'Rename card';

  @override
  String get rdCardTitle => 'Card title';

  @override
  String get rdRenameSegment => 'Rename segment';

  @override
  String get rdRenameService => 'Rename service';

  @override
  String get rdRenameTemplate => 'Rename template';

  @override
  String get rdSaveTitle => 'Save name';

  @override
  String get rdUseSource => 'Use original title';

  @override
  String get rdCardTitleHint => 'myPlan also shows this title. The library stays the same.';

  @override
  String get rdTemplateTitleHint => 'This changes the title in every service that uses this template card';

  @override
  String get rdMissingTitle => 'Enter a name';

  @override
  String get rdTitleLimit => 'Use up to 160 characters';

  @override
  String get rdTitleConflict => 'This name or its source changed. Check the current name before you try again.';

  @override
  String rdCurrentTitle(String name) {
    return 'The saved name is now “$name”';
  }

  @override
  String get rdNameDraft => 'Title draft available';

  @override
  String get rdKeepSavedName => 'Keep saved name';

  @override
  String get rdReplaceName => 'Replace with draft';

  @override
  String get rdChangedSource => 'The source changed. Copy any text you need before closing this draft.';

  @override
  String get rdNameUnconfirmed => 'The booth has not confirmed this name. Your draft is still here.';

  @override
  String get rdRetryName => 'Retry save';

  @override
  String get rdNameConfirmed => 'Name confirmed at the booth';

  @override
  String get rdNameSaving => 'Saving name…';

  @override
  String get rdTitleSaved => 'Card title saved';

  @override
  String get segmentRenamed => 'Segment name saved';

  @override
  String get segmentRenameTip => 'Rename segment';

  @override
  String get segmentRename => 'Rename';

  @override
  String get segmentRemove => 'Remove segment';

  @override
  String segmentActions(String name) {
    return 'Actions for $name';
  }

  @override
  String cardShortcut(String action) {
    return '$action · Double-click the card';
  }

  @override
  String get cardEarlier => 'Move earlier';

  @override
  String get cardLater => 'Move later';

  @override
  String get cardUp => 'Move up';

  @override
  String get cardDown => 'Move down';

  @override
  String get segmentUp => 'Move up';

  @override
  String get segmentDown => 'Move down';

  @override
  String segmentMoved(String name) {
    return '$name moved';
  }

  @override
  String get segmentRemoveTip => 'Remove this segment and its cards. Undo restores them.';

  @override
  String get segmentKeepTip => 'Remove template cards in the template';

  @override
  String segmentRemoved(String name) {
    return '$name removed';
  }

  @override
  String get lyricCheck => 'Refine lyrics';

  @override
  String get lyricScopeWords => 'Check words and spelling';

  @override
  String lyricChorusReason(int n) {
    return 'This occurs $n times in the song. Mark all occurrences as the chorus?';
  }

  @override
  String lyricRename(String name) {
    return 'Change the label to “$name”?';
  }

  @override
  String get lyricKeepLabelTip => 'Keep. Keeps the current label. The lyrics do not change.';

  @override
  String lyricAcceptLabelTip(String name) {
    return 'Accept. Changes the label in this song to “$name”. The lyrics and song order stay the same.';
  }

  @override
  String get lyricScopeSlides => 'Fit lyrics to slides';

  @override
  String get lyricReviewDone => 'No changes suggested';

  @override
  String get lyricChecking => 'Checking lyric references…';

  @override
  String get lyricReferenceMatched => 'Reference matched';

  @override
  String get lyricReferenceNoMatch => 'No matching reference';

  @override
  String get lyricReferenceUnavailable => 'The online lyric service is unavailable. Try again.';

  @override
  String get lyricUnchecked => 'Not checked';

  @override
  String get lyricUncheckedSave => 'No internet. Save the song now. Check the lyrics later.';

  @override
  String get planFindUnchecked => 'Lyrics not checked. Connect to the internet. Then select Refine lyrics.';

  @override
  String get lyricInternetUnavailable => 'Internet connection unavailable. Reconnect and select Refine lyrics.';

  @override
  String get lyricReviewChanged => 'Lyrics changed. Check again.';

  @override
  String get verseNumbers => 'Verse numbers';

  @override
  String get translationInReference => 'Translation in reference';

  @override
  String get scriptureFormat => 'Verse format';

  @override
  String get picScript => 'PIC manuscript';

  @override
  String get picScriptHint => 'Enter the reading here. Prepare the slides separately.';

  @override
  String get picScriptSaved => 'Manuscript saved. Slides unchanged.';

  @override
  String get picScriptLimit => 'Use 20,000 characters or fewer.';

  @override
  String get sungSaved => 'Singing language saved for this card.';

  @override
  String get speakerTopic => 'Title or topic';

  @override
  String get speakerTopicHint => 'Sermon, seminar or session title';

  @override
  String get speakerSaved => 'Speaker and title saved for this card.';

  @override
  String get deleteRundown => 'Delete rundown';

  @override
  String get deleteTemplate => 'Delete template';

  @override
  String get deleteRequested => 'Delete requested';

  @override
  String deleteRequestedBy(String name) {
    return '$name asked to delete this rundown.';
  }

  @override
  String get deleteRequestKeep => 'Keep rundown';

  @override
  String deleteRequestKept(String name) {
    return 'Kept “$name”.';
  }

  @override
  String get deleteLibrarySource => 'Delete from Library';

  @override
  String get deleteRundownBody => 'The template and all Library content will stay. You cannot undo this action.';

  @override
  String get deleteTemplateBody => 'Existing rundowns will keep their cards and layouts. You cannot undo this action.';

  @override
  String get deleteSourceBody =>
      'This removes the source and all its slides from the Library. You cannot undo this action.';

  @override
  String deleteDocumentTitle(String name) {
    return 'Delete “$name”?';
  }

  @override
  String deleteDocumentActions(String name) {
    return 'Actions for $name';
  }

  @override
  String deleteDocumentDone(String name) {
    return 'Deleted “$name”.';
  }

  @override
  String get deleteDocumentLive => 'Still in use in Live. End Live before deleting.';

  @override
  String deleteSourceInUse(String name) {
    return 'Remove the source from “$name” before deleting it from the Library.';
  }

  @override
  String get deleteSourceLinked => 'A rundown, template or playlist still uses this source.';

  @override
  String get deleteDocumentChanged => 'The item changed. Check it again before deleting.';

  @override
  String get deleteDocumentFailed => 'Could not confirm deletion. Check the connection and the list.';

  @override
  String get lyricCheckerBusy => 'Another lyric check is running. Wait for it to finish, then select Refine lyrics.';

  @override
  String get lyricRulesUnavailable => 'Spelling rules have not loaded. Check the installation if this continues.';

  @override
  String get lyricReviewFailed => 'Could not check lyrics. Try again.';

  @override
  String get libraryMediaAll => 'All media';

  @override
  String get libraryMediaBackgrounds => 'Backgrounds';

  @override
  String get librarySongArt => 'Background collection';

  @override
  String get libraryBackgroundFiles => 'Background files';

  @override
  String get tabSongArtTip =>
      'Background collection. Shows the backgrounds that come with the app and the ones your church made. The screens do not change.';

  @override
  String get tabBackgroundFilesTip =>
      'Background files. Shows the pictures and videos that you imported as backgrounds. The screens do not change.';

  @override
  String get libraryMediaStandalone => 'Posters & videos';

  @override
  String get libraryImportBackground => 'Import background';

  @override
  String get libraryNoBackgrounds => 'No background files yet';

  @override
  String get libraryMediaMotion => 'Motion background';

  @override
  String get libraryMediaStill => 'Still background';

  @override
  String get clipEdit => 'Edit playback';

  @override
  String get clipApply => 'Apply to card';

  @override
  String get clipScope => 'Changes apply the next time this card goes live';

  @override
  String get clipDefaults => 'Use playback defaults';

  @override
  String get clipSaved => 'Card playback saved';

  @override
  String get clipChanged => 'The file or settings changed. Reopen the card.';

  @override
  String get clipFraming => 'Frame';

  @override
  String get clipFit => 'Fit';

  @override
  String get clipFill => 'Fill';

  @override
  String get clipFitTip => 'Show the full image';

  @override
  String get clipFillTip => 'Crop the edges to fill the screen';

  @override
  String get clipAfter => 'At video end';

  @override
  String get clipHold => 'Hold last frame';

  @override
  String get clipLoop => 'Loop clip';

  @override
  String get clipNext => 'Trigger next cue';

  @override
  String get clipAdvanceTip => 'The next cue goes on air automatically';

  @override
  String get clipTrim => 'Trim';

  @override
  String get clipZoomIn => 'Zoom to selection';

  @override
  String get clipZoomOut => 'Show full timeline';

  @override
  String get clipPlaySelection => 'Play clip';

  @override
  String get clipPlayFromHere => 'Play from here';

  @override
  String get clipResume => 'Resume clip';

  @override
  String get clipReplay => 'Replay clip';

  @override
  String get clipGoStart => 'Go to clip start';

  @override
  String get clipGoEnd => 'Go to clip end';

  @override
  String get clipPreviewSilent => 'Silent preview';

  @override
  String get clipPosition => 'Preview position';

  @override
  String get clipMarkStart => 'Start here';

  @override
  String get clipMarkEnd => 'End here';

  @override
  String get clipSeekHint => 'Select a point to preview it. Drag the ends to trim the clip.';

  @override
  String get clipNeedsBooth => 'Move the marker to see a frame. Update the booth app to play the clip on the web.';

  @override
  String get clipPreviewRetry => 'Preview stopped. Try to play the clip again.';

  @override
  String get clipIn => 'Start';

  @override
  String get clipOut => 'End';

  @override
  String get clipFormat => 'Use minutes and seconds, for example 1:24.5';

  @override
  String get clipRangeError => 'Set the end after the start and within the video.';

  @override
  String get clipVolume => 'Volume (%)';

  @override
  String get clipFade => 'Audio fade (ms)';

  @override
  String get clipAudioRange => 'Volume 0–150%. Fade 0–5000 ms.';

  @override
  String get clipMuted => 'Muted';

  @override
  String get clipNoAudio => 'No audio track';

  @override
  String get clipRetry => 'Retry preview';

  @override
  String get clipUnavailable => 'Preview unavailable';

  @override
  String get clipDecode => 'Can’t read file';

  @override
  String get clipInvalid => 'Check the trim points';

  @override
  String clipFindDecode(String file) {
    return 'Cannot read “$file”. Choose another file.';
  }

  @override
  String clipFindRange(String file) {
    return 'Trim points exceed “$file”. Adjust playback.';
  }

  @override
  String get clipReplace => 'Replace file';

  @override
  String clipReplaceFor(String name) {
    return 'Replace file on “$name”';
  }

  @override
  String get clipReplaceHint => 'Changing between picture and video resets playback on this card';

  @override
  String get clipReplaceRange => 'The new video plays in full. Other playback settings stay the same.';

  @override
  String get clipReplaceKeep => 'This card keeps its playback settings';

  @override
  String get clipReplaced => 'File replaced';

  @override
  String get clipNewFileLive => 'Show new file live';

  @override
  String clipReplacement(String file) {
    return 'New file · $file';
  }

  @override
  String get clipReview => 'Check the file before playback';

  @override
  String clipReviewOutput(String name) {
    return 'Preview on $name';
  }

  @override
  String get clipLength => 'Clip length';

  @override
  String get clipUnknownLength => 'Duration unknown. Play from the start.';

  @override
  String get clipLiveSaved => 'The card has new settings. Replay uses the current clip.';

  @override
  String get pictureLiveSaved => 'Changes to the picture apply the next time the card goes live';

  @override
  String get clipPlaySaved => 'Show new version live';

  @override
  String clipSavedRange(String start, String end) {
    return 'Saved · $start–$end';
  }

  @override
  String get clipToEnd => 'end';

  @override
  String get clipReplayLive => 'Replay the clip on air';

  @override
  String get clipLiveError => 'This file did not play. Check the card in Edit.';

  @override
  String clipAutomaticTarget(String name) {
    return 'At the end of the video, “$name” goes on air';
  }

  @override
  String get clipScreen => 'Preview screen';

  @override
  String get clipLoadError => 'Check the file or choose another one';

  @override
  String get clipNoSave => 'You can view this card. Reconnect with editing access to save.';

  @override
  String get segMedia => 'Music, background & countdown';

  @override
  String get segSaved => 'Music, background & countdown saved';

  @override
  String get segSave => 'Save segment';

  @override
  String get segChanged => 'Segment changed. Reopen the editor.';

  @override
  String get segCurrent => 'Changes apply the next time the card plays';

  @override
  String get segTimingHint => 'The new timing starts with the next card. You can also restart this card in Live.';

  @override
  String get segTimingAtTake => 'The next slide uses the new timing. Select the current slide again to use it now.';

  @override
  String get segTimingOnSlide => 'The next slide uses the new timing.';

  @override
  String get segReplaySlide => 'Replay slide';

  @override
  String get segReplaySlideHint => 'Show the current slide again with the saved timing.';

  @override
  String get segMediaNext => 'The next slide uses the changes. To show them now, apply them in Live.';

  @override
  String get segTimingNext => 'The new timing starts with the next card';

  @override
  String get segRestartCard => 'Restart card';

  @override
  String get segRestartCardHint => 'Replay this card with the saved settings';

  @override
  String get segSaveStart => 'Save & start countdown';

  @override
  String get segSaveStop => 'Save & stop countdown';

  @override
  String get segSaveUpdate => 'Save & update countdown';

  @override
  String get segLiveTimerHint => 'This segment is live. Only the countdown changes now.';

  @override
  String get segSavedCheckLive => 'Segment saved. Check the countdown in Live.';

  @override
  String get segApplyHint => 'Save here. In Live, apply the changes now or play the next card.';

  @override
  String get segNextCard => 'Applies when another card in this segment goes live';

  @override
  String get segNeedsCard => 'Add a card to this segment to play its media';

  @override
  String get segPending => 'Changes are not yet live';

  @override
  String get segApplyNow => 'Apply media';

  @override
  String get segTimerStart => 'Start countdown';

  @override
  String get segTimerUpdate => 'Update countdown';

  @override
  String get segTimerRemove => 'Remove countdown';

  @override
  String get segScope => 'Applies to all cards in this segment';

  @override
  String get segCopy => 'Copy from segment';

  @override
  String get segSequence => 'Slide & card timing';

  @override
  String get segAdvance => 'Slide and card changes';

  @override
  String get segWait => 'Keep on screen';

  @override
  String get segWaitVideo => 'Hold the last frame';

  @override
  String get segAfter => 'After a set time';

  @override
  String segTimed(String time) {
    return 'Advance after $time s';
  }

  @override
  String segSlideTimed(String time) {
    return '$time s per slide';
  }

  @override
  String get segVideoNext => 'Play the next card';

  @override
  String get segLoopClip => 'Loop video';

  @override
  String get segLoopCard => 'Loop slides';

  @override
  String get segFollow => 'Use segment timing';

  @override
  String segRule(String rule) {
    return 'From segment · $rule';
  }

  @override
  String get segDuration => 'Seconds per slide';

  @override
  String get segPictureSeconds => 'Image duration (s)';

  @override
  String get segInvalidSeconds => 'Enter a whole number from 1 to 86,400 seconds';

  @override
  String get segPerSlide => 'Seconds per slide';

  @override
  String get segPictureEdit => 'Edit picture playback';

  @override
  String segOverrideCount(String count) {
    return 'Cards with their own timing · $count';
  }

  @override
  String get segMediaTiming => 'Videos use the clip range from Edit playback';

  @override
  String get segRepeat => 'Repeat segment';

  @override
  String get segRepeating => 'Repeating';

  @override
  String get segBlocksAdvance => 'Automatic playback stops at this card';

  @override
  String get segTemplateTiming => 'Change the timing of this card in the template';

  @override
  String get segCheckTiming => 'Card timing changed. Open “Music, background & countdown” again.';

  @override
  String get segReplaceDraft => 'This replaces the settings you have not saved';

  @override
  String get segResetDraft => 'Restore the saved settings?';

  @override
  String segCopyDraft(String name) {
    return 'Copy settings from $name?';
  }

  @override
  String get segRestore => 'Restore';

  @override
  String get segWrapHint => 'After the last card, the segment starts again';

  @override
  String get segStopHint => 'The last slide stays on screen until you go to the next segment';

  @override
  String get segAutoAdvance => 'Play automatically';

  @override
  String get segSpaceHint => 'In Live, press Space to show the next slide or picture';

  @override
  String get segPictureTimeHint => 'For a different duration, use Picture advance on the picture card';

  @override
  String get segPlayOnce => 'The next card goes on air when the clip ends';

  @override
  String get segVideoStopHint => 'No playable card follows this video in the segment. The last frame stays on screen.';

  @override
  String get segStartView => 'Countdown start';

  @override
  String get segStartHint => 'The preview shows the initial countdown. The timer in Live stays the same.';

  @override
  String segTrackLabel(int index, int total) {
    return 'Track $index of $total';
  }

  @override
  String segVolumeLabel(int value) {
    return 'Volume $value%';
  }

  @override
  String get segMediaSaved => 'Saved';

  @override
  String get segHiddenTimer => 'Countdown hidden';

  @override
  String get segHideAtEnd => 'Hide';

  @override
  String segScreens(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count screens', one: '1 screen');
    return '$_temp0';
  }

  @override
  String segMusicCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count tracks', one: '1 track');
    return 'Music · $_temp0';
  }

  @override
  String get segMusicPlaying => 'Music playing';

  @override
  String get segMusicStarting => 'Loading music…';

  @override
  String get segMusicStopped => 'Music stopped';

  @override
  String get segMusicMuted => 'Music muted';

  @override
  String get segActive => 'On';

  @override
  String get segAutoHold => 'Waiting for operator';

  @override
  String get segMusic => 'Background music';

  @override
  String get segWithMusic => 'Play segment music';

  @override
  String get segMusicAcross => 'The music continues when you change cards in this segment';

  @override
  String get segChooseMusic => 'Select track';

  @override
  String get segImportMusic => 'Add audio';

  @override
  String get segMusicTip => 'Music pauses for videos with audio. It resumes after the video.';

  @override
  String get segMusicVolume => 'Music volume (%)';

  @override
  String get segLogo => 'Logo';

  @override
  String get segWithLogo => 'Show logo';

  @override
  String get segChooseLogo => 'Select image';

  @override
  String get reloadMedia => 'Reload media library';

  @override
  String get mediaLoadFailed => 'Could not load the media library. Try again.';

  @override
  String get segImportLogo => 'Add image';

  @override
  String get segOpacity => 'Logo opacity (%)';

  @override
  String get segLogoTip => 'Use a transparent PNG. The logo keeps its proportions.';

  @override
  String get segUseLibrary => 'Add the file in “Music, background & countdown” on the booth computer';

  @override
  String get segAssetError => 'Cannot open the file. Select another file.';

  @override
  String get segAssetEmpty => 'No matching files';

  @override
  String segMissingFile(String name) {
    return 'Missing · $name';
  }

  @override
  String get segPercentError => 'Enter a value from 0 to 100';

  @override
  String get segTimer => 'Countdown';

  @override
  String get segWithTimer => 'Show countdown';

  @override
  String get segTimerLength => 'Duration (mm:ss)';

  @override
  String get segTimerLabel => 'Caption (optional)';

  @override
  String get segTimerExample => 'Service starts in';

  @override
  String get segTimeError => 'Enter a duration from 0:01 to 24:00:00';

  @override
  String get segCaptionError => 'Use up to 120 characters on one line';

  @override
  String get segTextStyle => 'Text style';

  @override
  String get segTextColor => 'Text color';

  @override
  String get segBold => 'Bold digits';

  @override
  String get segBacking => 'Contrast background';

  @override
  String get segPosition => 'Position and size';

  @override
  String get segPositionReset => 'Reset position and size';

  @override
  String get segRestoreSaved => 'Restore saved segment settings';

  @override
  String get segOutput => 'Output screen';

  @override
  String get segAll => 'All except Stage';

  @override
  String get segIndividual => 'Choose screens';

  @override
  String get segOneOutput => 'Select at least one screen.';

  @override
  String get segOutputMissing => 'Output unavailable. Select another screen.';

  @override
  String get segLinked => 'All outputs except Stage share this size and position';

  @override
  String get segPerOutput => 'Set the position for each screen';

  @override
  String get segDrag => 'Drag to move. Drag a handle to resize.';

  @override
  String get segKeys => 'Arrows move 1 px. Shift moves 10 px. Ctrl resizes. Alt stops snapping.';

  @override
  String get segBlank => 'Empty screen';

  @override
  String get segLive => 'The segment\'s music, background and countdown stopped';

  @override
  String get segControl => 'Segment controls';

  @override
  String get segPauseAdvance => 'Pause timed changes';

  @override
  String get segResumeAdvance => 'Resume timed changes';

  @override
  String get segAdvancePaused => 'Slide changes paused';

  @override
  String segSecondsLeft(int time) {
    return '$time s left';
  }

  @override
  String get segPauseTimer => 'Pause countdown';

  @override
  String get segResumeTimer => 'Resume countdown';

  @override
  String get segRestartTimer => 'Restart countdown';

  @override
  String get segHideTimer => 'Hide countdown';

  @override
  String get segShowTimer => 'Show countdown';

  @override
  String get segEndTimer => 'Stop countdown';

  @override
  String get segTimerStopped => 'Countdown paused';

  @override
  String get segHideLogo => 'Hide logo';

  @override
  String get segShowLogo => 'Show logo';

  @override
  String get segStopMusic => 'Stop music';

  @override
  String get segPlayMusic => 'Play music';

  @override
  String get segDucked => 'Music paused for video';

  @override
  String get segMusicPausedShort => 'Music paused';

  @override
  String get segMusicError => 'Music unavailable';

  @override
  String get segLogoError => 'Logo unavailable';

  @override
  String get segLast => 'Space for next segment';

  @override
  String get segPlayTracks => 'Loop audio tracks';

  @override
  String get segMusicAdd => 'Add track';

  @override
  String get segPreviousTrack => 'Previous track';

  @override
  String segTrackUp(String name) {
    return 'Move $name up';
  }

  @override
  String segTrackDown(String name) {
    return 'Move $name down';
  }

  @override
  String get segTrackLimit => 'Maximum 256 tracks';

  @override
  String get segMusicLink => 'YouTube link';

  @override
  String get segMusicLinkHint => 'YouTube or YouTube Music link';

  @override
  String get segMusicLinkAdd => 'Add the tracks from the link';

  @override
  String get segMusicLinkAddTip =>
      'Add the tracks from the link. Adds the songs of the link to the end of the music list. Nothing is saved until you save the segment.';

  @override
  String get segMusicLinkTip =>
      'Use a song, playlist or album link. The booth downloads the songs first and plays them without the internet.';

  @override
  String segMusicDownloading(int ready, int total) {
    return 'YouTube songs are downloading · $ready of $total ready';
  }

  @override
  String segMusicFailed(String title) {
    return 'Cannot download · $title. The booth tries again.';
  }

  @override
  String segMusicLinkAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tracks added',
      one: '1 track added',
      zero: 'The list already has every track from this link',
    );
    return '$_temp0';
  }

  @override
  String get segMusicLinkFailed =>
      'The booth cannot open this link. Check the link and the internet connection of the booth.';

  @override
  String get segMusicLinkInvalid => 'Paste a link from youtube.com, music.youtube.com or youtu.be.';

  @override
  String get segMusicShuffle => 'Shuffle the tracks';

  @override
  String get segMusicCrossfade => 'Crossfade between tracks (seconds)';

  @override
  String get segCrossfadeError => 'Enter a crossfade from 0 to 20 seconds.';

  @override
  String segAllTracks(int count) {
    return 'Show all $count tracks';
  }

  @override
  String segAllTracksTip(int count) {
    return 'Show all $count tracks. Shows every track in the music list. The music does not change.';
  }

  @override
  String get segFewerTracks => 'Show fewer tracks';

  @override
  String get segFewerTracksTip =>
      'Show fewer tracks. Shows only the first 8 tracks of the list. The music does not change.';

  @override
  String get segRemoveTracks => 'Remove all tracks';

  @override
  String get segRemoveTracksTip =>
      'Remove all tracks. Takes every track out of the music list. The files stay in the media library. Undo returns the tracks. Nothing is saved until you save the segment.';

  @override
  String segTracksRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tracks removed',
      one: '1 track removed',
    );
    return '$_temp0';
  }

  @override
  String get segRemoveTracksUndoTip =>
      'Undo. Returns the removed tracks to the music list. Nothing is saved until you save the segment.';

  @override
  String get segFirstCard => 'The countdown continues when you change cards or loop the segment';

  @override
  String get segTimeMode => 'Countdown mode';

  @override
  String get segFromDuration => 'Duration';

  @override
  String get segUntilClock => 'Specific time';

  @override
  String get segEndClock => 'End time today (hh:mm)';

  @override
  String segBoothNow(String time) {
    return 'It is now $time at the booth';
  }

  @override
  String get segClockError => 'Enter a time from 00:00 to 23:59';

  @override
  String get segClockHelp => 'Uses the booth clock today. If the time has passed, the countdown ends immediately.';

  @override
  String get segAtZero => 'At zero';

  @override
  String get segAtZeroHide => 'Hide countdown';

  @override
  String get segAtZeroLabel => 'Show message';

  @override
  String get segFinishText => 'End message';

  @override
  String get segFinishExample => 'The service will start shortly';

  @override
  String get segReviewEnd => 'Preview end message';

  @override
  String get segReviewTime => 'Preview countdown';

  @override
  String get segTimerDone => 'Time is up';

  @override
  String get segTimerEndHint => 'The cards continue to play';

  @override
  String get segClockRecheck => 'Use the booth clock again';

  @override
  String get segMusicOnCard => 'Music on this card';

  @override
  String get segFollowAudio => 'Pause for video sound';

  @override
  String get segFollowPicture => 'Follow segment music';

  @override
  String get segKeepMusic => 'Continue music';

  @override
  String get segPauseMusic => 'Pause music on this card';

  @override
  String get segMixWarning => 'Music and video audio play together';

  @override
  String get segPictureBackground => 'Use segment background';

  @override
  String get segChooseBackground => 'Select image or video';

  @override
  String get segBackgroundHelp => 'Videos repeat silently. Cards can use their own backgrounds.';

  @override
  String get segHideBackground => 'Hide segment background';

  @override
  String get segShowBackground => 'Show segment background';

  @override
  String get segTracks => 'Audio tracks';

  @override
  String get segBackgroundOnly => 'Preview background only';

  @override
  String get segOutputBackground => 'This preset shows only the background. Use Choose screens to add this layer.';

  @override
  String get segOutputExcluded => 'To show this layer, select this screen under Output screen';

  @override
  String get segFindFile => 'Search files or folders';

  @override
  String get segFileNoMatch => 'No matching files';

  @override
  String get segNoTimerToday => 'This time has passed. The countdown will end immediately.';

  @override
  String get segNotSaved => 'Keep editing';

  @override
  String get segDiscard => 'Discard changes';

  @override
  String get segDiscardPrompt => 'Discard segment changes?';

  @override
  String get rdBlank => 'Start empty';

  @override
  String get rdStarterWorship => 'Sunday service';

  @override
  String get rdStarterPrayer => 'Prayer meeting';

  @override
  String get rdStarterChristmas => 'Christmas service';

  @override
  String get rdStarterTalk => 'Seminar';

  @override
  String rdStarterLabel(String name) {
    return 'Outline · $name';
  }

  @override
  String get rdStarterHint => 'Add your songs and files after you create the rundown';

  @override
  String get rdStarterHintTemplate => 'You can reuse these segments for future services';

  @override
  String get rdAutoHint =>
      'Announcement slides advance and loop. Change the timing in “Music, background & countdown”.';

  @override
  String get rdWelcome => 'Welcome';

  @override
  String get rdPraise => 'Praise and worship';

  @override
  String get rdReading => 'Scripture reading';

  @override
  String get rdSermon => 'Sermon';

  @override
  String get rdResponse => 'Response and offering';

  @override
  String get rdSending => 'Blessing';

  @override
  String get rdClosing => 'Closing';

  @override
  String get rdAnnouncements => 'Announcements';

  @override
  String get rdPrayer => 'Prayer';

  @override
  String get rdReflection => 'Reflection';

  @override
  String get rdCarol => 'Christmas songs';

  @override
  String get rdTalk => 'Presentation';

  @override
  String get rdDiscussion => 'Questions and answers';

  @override
  String get rdSource => 'Start with';

  @override
  String get rdFirst => 'First segment';

  @override
  String get rdFirstHint => 'Announcements';

  @override
  String get rdName => 'Service name';

  @override
  String get rdNameHint => 'Sunday service';

  @override
  String get rdTemplateName => 'Template name';

  @override
  String get rdTemplateSource => 'Copy segments from';

  @override
  String get rdTemplateTip => 'Copies cards and segment settings';

  @override
  String get rdDate => 'Date (dd/mm/yyyy)';

  @override
  String get rdDateError => 'Enter a valid day, month, and year.';

  @override
  String get rdDayBack => 'Previous day';

  @override
  String get rdDayNext => 'Next day';

  @override
  String get rdSchedule => 'Service times (optional)';

  @override
  String get editSaveUnconfirmed => 'The booth has not confirmed the save. Check the rundown before you try again.';

  @override
  String get editSaveFailed => 'Not saved. Check the drive on the booth computer. Then try again.';

  @override
  String get rdOffline => 'Reconnect to save. Your draft is still here.';

  @override
  String get rdClockFormat => 'hh:mm';

  @override
  String get rdStarts => 'Start time';

  @override
  String get rdEnds => 'End time';

  @override
  String get rdStartTip => 'A countdown can follow the service start time';

  @override
  String get rdCreate => 'Create rundown';

  @override
  String get rdTemplateCreate => 'Create template';

  @override
  String get rdDetails => 'Service details';

  @override
  String get rdTemplateEdit => 'Template details';

  @override
  String get rdSave => 'Save changes';

  @override
  String get rdStale => 'Details changed. Reopen this form.';

  @override
  String rdSaved(String name) {
    return 'Saved $name';
  }

  @override
  String get rdSame => 'A rundown already uses this name and date. Change one of them.';

  @override
  String get rdSameTemplate => 'Template name in use. Choose another name.';

  @override
  String rdBothChanged(String field) {
    return '$field changed. Which value should stay?';
  }

  @override
  String get rdUseLatest => 'Use saved value';

  @override
  String get rdUseDraft => 'Keep my draft';

  @override
  String rdDurationGone(String name, String duration) {
    return 'You cannot set “$name” to $duration. The card was removed or locked.';
  }

  @override
  String get rdSkipDuration => 'Discard this duration';

  @override
  String get rdOpenLive => 'Open in Live';

  @override
  String get rdOpenSafe => 'Opening this rundown keeps the screens unchanged. Press Space when you are ready to start.';

  @override
  String get rdNoCards => 'Add a card in Edit before you start';

  @override
  String get rdNeedsContent => 'Add content to the card before you start';

  @override
  String get rdOpenCard => 'Open card';

  @override
  String get rdInEdit => 'Edit rundown';

  @override
  String get rdFresh => 'Prepare your first service';

  @override
  String get rdEmptyHint => 'Add a song, text, image or video in Edit';

  @override
  String get rdStartNew => 'Select Add rundown to begin';

  @override
  String get rdNoSongs => 'No songs yet';

  @override
  String get rdNoDecks => 'No presentations yet';

  @override
  String get rdNoMatches => 'No results. Try fewer words.';

  @override
  String get rdChooseKind => 'Content type';

  @override
  String get rdEditHint => 'Changes are saved here. Open this rundown in Live when you are ready.';

  @override
  String get rdOpenHint => 'Open in Live without sending a slide';

  @override
  String get rdReady => 'Ready to start';

  @override
  String rdDateLabel(String time) {
    return 'Start at $time';
  }

  @override
  String get rdPickRundown => 'Choose a rundown';

  @override
  String get segPausedOnCard => 'Music paused on this card';

  @override
  String segTimedTarget(String name) {
    return 'When the time runs out, “$name” goes on air';
  }

  @override
  String get layoutOpen => 'Edit this card’s layout';

  @override
  String get layoutEditCard => 'Edit layout';

  @override
  String get layoutLoadingPresets => 'Loading display presets…';

  @override
  String get layoutPresetsFailed => 'Could not load display presets.';

  @override
  String get layoutLoadPresets => 'Reload display presets';

  @override
  String get layoutOnly => 'Only this card changes. The preset stays the same.';

  @override
  String layoutSongScope(int count) {
    return 'This card has $count slides. The preset stays the same.';
  }

  @override
  String layoutSongLive(int count) {
    return 'This card has $count slides. After saving, select the live slide again or advance.';
  }

  @override
  String get layoutCardLive => 'This card is live. After saving, select this slide again or go to another slide.';

  @override
  String get layoutMediaLive => 'This card is live. After saving, select the card again in Live.';

  @override
  String get layoutSave => 'Save to card';

  @override
  String get layoutUseDefault => 'Automatic by content type';

  @override
  String get layoutFailed => 'Approximate preview · Booth image unavailable';

  @override
  String get layoutMissing => 'The booth cannot read one of the files.';

  @override
  String get layoutTextLarge => 'Text needs more space. Widen the box, split the slide or reduce the size.';

  @override
  String layoutFontMissing(String font) {
    return '$font is unavailable. The screen uses a substitute.';
  }

  @override
  String get layoutCurrent => 'Slide breaks are locked until another card is on air.';

  @override
  String get layoutStale => 'This card has changed. Close the editor and open the card again.';

  @override
  String get layoutLayers => 'Layers and visibility';

  @override
  String get layoutPosition => 'Position and size';

  @override
  String layoutCoordinates(int width, int height) {
    return 'Layout pixels · $width × $height';
  }

  @override
  String get layoutEffects => 'Text effects';

  @override
  String get layoutOptions => 'Preset options';

  @override
  String get layoutPickFont => 'Search fonts';

  @override
  String get layoutNoFonts => 'No matching fonts';

  @override
  String get layoutWeight => 'Bold';

  @override
  String get layoutItalic => 'Italic';

  @override
  String get layoutDivider => 'Slide breaks';

  @override
  String layoutFirstWords(int slide) {
    return 'Start of slide $slide';
  }

  @override
  String get layoutBreakHint => 'Choose the first word of the next slide. The arrows move one word.';

  @override
  String get layoutSearchWord => 'Find a starting word';

  @override
  String layoutPreviewFont(String font) {
    return 'Font preview · $font';
  }

  @override
  String get layoutDivide => 'Split verse';

  @override
  String get layoutMoreHere => 'Move one word to this slide';

  @override
  String get layoutLessHere => 'Move one word to the next slide';

  @override
  String get layoutReference => 'Each slide keeps the verse reference';

  @override
  String get layoutBack => 'Back to card';

  @override
  String get layoutBackLyrics => 'Back to lyrics';

  @override
  String get layoutBackLyricDraft => 'Back to lyric draft';

  @override
  String get layoutBackSlides => 'Back to slides';

  @override
  String get layoutReset => 'Use the original text boxes';

  @override
  String get layoutRefresh => 'Retry preview';

  @override
  String get layoutExample => 'Example slide';

  @override
  String get layoutExampleSong => 'Let all the earth sing';

  @override
  String get layoutDiscard => 'Discard the layout changes?';

  @override
  String get layoutMyCard => 'This card’s display';

  @override
  String get layoutShowSaved => 'Show saved layout';

  @override
  String get layoutRedo => 'Redo';

  @override
  String get layoutKeep => 'Keep editing';

  @override
  String get layoutBackToRundown => 'Back to rundown';

  @override
  String get layoutNotesNow => 'Current slide notes';

  @override
  String get layoutNotesNext => 'Next slide notes';

  @override
  String get layoutSavedView => 'Saved layout';

  @override
  String get layoutReturnDraft => 'Show changes';

  @override
  String get layoutAppearance => 'Background and transitions';

  @override
  String layoutMoveText(String word, int slide) {
    return 'Move “$word” to slide $slide';
  }

  @override
  String get layoutWaitSave => 'Save changes to this card only';

  @override
  String get layoutPresetDiscard => 'Discard unsaved preset changes?';

  @override
  String layoutDefaultName(String name) {
    return 'Automatic · $name';
  }

  @override
  String get layoutPresetCopy => 'Duplicate preset';

  @override
  String get layoutPresetApply => 'Save preset';

  @override
  String get layoutPresetName => 'Preset name';

  @override
  String get layoutPresetIntro => 'Choose a preset to edit';

  @override
  String layoutEditPreset(String name) {
    return 'Edit preset “$name”';
  }

  @override
  String layoutScope(String name) {
    return 'Affects all cards that use $name';
  }

  @override
  String get layoutSwitch => 'Save or discard your changes first';

  @override
  String get layoutPresetDuplicate => 'Create a copy';

  @override
  String get layoutPresetDuplicateName => 'Name for the copy';

  @override
  String get layoutEditName => 'Rename preset';

  @override
  String get layoutNameLimit => 'Use 1 to 64 characters';

  @override
  String layoutPictureTitle(String screen) {
    return 'Picture on $screen';
  }

  @override
  String layoutCopy(String screen) {
    return 'Copy to $screen';
  }

  @override
  String layoutCopied(String screen) {
    return 'Copied the layout to $screen';
  }

  @override
  String get layoutCopyExplain => 'Replaces the layout and background. You can undo this.';

  @override
  String layoutResetOne(String screen) {
    return 'Restore saved layout on $screen';
  }

  @override
  String get layoutCenterBox => 'Center on screen';

  @override
  String get layoutFitWhole => 'Show whole picture';

  @override
  String get layoutFillFrame => 'Fill screen';

  @override
  String get layoutKeepRatio => 'Keep proportions';

  @override
  String get layoutUseContent => 'Follow the card and segment';

  @override
  String get layoutUseClear => 'Transparent';

  @override
  String get layoutUseSolid => 'Solid color';

  @override
  String get layoutUseBlack => 'Black';

  @override
  String get layoutResetFrame => 'Use the card’s framing';

  @override
  String layoutHidden(String screen) {
    return 'Slide hidden on $screen';
  }

  @override
  String get previewMask => 'LED mask in preview';

  @override
  String get sharedBackdrop => 'Shared background';

  @override
  String get speakerMonitor => 'Speaker monitor';

  @override
  String get speakerMonitorOn =>
      'The current slide fills most of the screen. The next slide and Stage timer stay in view. Turn this off to restore your layout.';

  @override
  String get speakerMonitorOff => 'Turn this on for large slides and a Stage timer. Your layout stays saved.';

  @override
  String get otherStageLayouts => 'More layouts';

  @override
  String get layoutShowContent => 'Show slide';

  @override
  String get layoutMediaOn => 'Picture size';

  @override
  String get layoutArtSearch => 'Search photos and videos';

  @override
  String get layoutNoArt => 'No matching file';

  @override
  String get layoutFontForAll => 'Use this font across this screen';

  @override
  String get layoutVisible => 'Logos and graphics';

  @override
  String get layoutReplacePreset => 'Replace this card’s layout?';

  @override
  String layoutReplaceWith(String name) {
    return 'Apply the “$name” preset';
  }

  @override
  String get layoutRemovePreset => 'Remove preset';

  @override
  String get layoutBoxFull => 'Full screen';

  @override
  String get layoutBoxLow => 'Lower third';

  @override
  String get layoutBoxHigh => 'Top banner';

  @override
  String get layoutArrange => 'Arrange text';

  @override
  String get layoutScreenBackdrop => 'Background';

  @override
  String get layoutKeepCard => 'Keep the card layout';

  @override
  String get layoutPictureMarginsHint => 'Set the guide distance from each edge as a percentage of the screen.';

  @override
  String get layoutMarginsHint =>
      'Set each margin as a percentage of this screen. Text outside the guides can be cut off.';

  @override
  String get layoutMinType => 'Limit text shrinking';

  @override
  String get layoutMinPercent => 'Minimum size';

  @override
  String layoutMinHint(int n) {
    return 'Keep at least $n% of the original font size';
  }

  @override
  String get layoutDefaultMargins => 'Reset margins to 5%';

  @override
  String get layoutFitScreens => 'Fit to all screens';

  @override
  String get layoutFitting => 'Checking text on each screen…';

  @override
  String get layoutFitOne => 'The verse fits on one slide';

  @override
  String layoutFitChange(int n) {
    return 'The verse fits on $n slides. Check the breaks in the right panel.';
  }

  @override
  String layoutFitManual(String screens) {
    return 'Enlarge the text box on $screens, then try again.';
  }

  @override
  String get layoutFitFailed => 'Could not check the verse. Try again or choose the slide count.';

  @override
  String get layoutCopyTextStyle => 'Copy text style';

  @override
  String get layoutPasteTextStyle => 'Paste text style';

  @override
  String get layoutStyleStored => 'Text style copied. Select another text box and choose Paste text style.';

  @override
  String planFindFloor(int n, String screen) {
    return 'Text does not fit at $n% on $screen. Split the slide or enlarge the text box.';
  }

  @override
  String get layoutCompareScreens => 'Compare changes';

  @override
  String get layoutEndCompare => 'Close comparison';

  @override
  String get layoutPrevious => 'Previous versions';

  @override
  String get layoutEmptyHistory => 'No earlier versions. Save a change to keep the previous version here.';

  @override
  String get layoutHistoryHint => 'Check each screen. Open this version in the editor to restore it.';

  @override
  String get layoutReadFailed => 'Could not load previous versions. Try again.';

  @override
  String layoutVersionLabel(String date) {
    return 'Replaced $date';
  }

  @override
  String get layoutVersionDraft => 'Open in editor';

  @override
  String get layoutRestored => 'The earlier version is open in the editor. Save to use it.';

  @override
  String get layoutIncompatible => 'The screens for this preset have changed. Close and reopen the editor.';

  @override
  String get layoutCopyOther => 'Copy to another screen';

  @override
  String get layoutCardDwell => 'Picture advance';

  @override
  String get layoutMediaTrim => 'Edit playback';

  @override
  String get layoutSourcePreview => 'Original file';

  @override
  String get outputPreviousSlide => 'Previous slide';

  @override
  String get outputNextSlide => 'Next slide';

  @override
  String bibleAfterCard(String card) {
    return 'After “$card”';
  }

  @override
  String get bibleSearchExample => 'Try “Yohanes 3:16” or “kasih”';

  @override
  String get bibleNoMatch => 'No verses found. Check the reference or use fewer words.';

  @override
  String biblePreviewHere(String screen) {
    return 'Preview on $screen';
  }

  @override
  String get bibleSearchMissing => 'Select a rundown first';

  @override
  String get biblePreviewReading => 'Preparing slides…';

  @override
  String get bibleSeeResults => 'Back to results';

  @override
  String get layoutPickTranslation => 'Search translations';

  @override
  String get layoutChooseSlide => 'Choose a slide to preview';

  @override
  String get layoutSlideSearch => 'Search by number, section or text';

  @override
  String get outputDestinations => 'Output screens';

  @override
  String get outputRoom => 'Audience';

  @override
  String get outputStream => 'Broadcast';

  @override
  String get outputAlpha => 'Transparent output';

  @override
  String get outputStage => 'Stage';

  @override
  String get outputLayers => 'Elements';

  @override
  String get outputAddLayer => 'Add element';

  @override
  String outputLayerSettings(String name) {
    return 'Arrange $name';
  }

  @override
  String outputHide(String name) {
    return 'Hide $name';
  }

  @override
  String outputShow(String name) {
    return 'Show $name';
  }

  @override
  String get outputLock => 'Lock position and size';

  @override
  String get outputUnlock => 'Unlock position and size';

  @override
  String get outputCopyLayer => 'Duplicate element';

  @override
  String get outputDeleteLayer => 'Delete element';

  @override
  String outputLayerHidden(String screen) {
    return 'Element hidden on $screen';
  }

  @override
  String get outputBackLayout => 'Screen layout';

  @override
  String get outputLayout => 'Layout';

  @override
  String get outputStageLayout => 'Stage layout';

  @override
  String get outputStageNotes => 'Text & notes';

  @override
  String get outputStagePair => 'Now & next';

  @override
  String get outputStagePreview => 'Slide previews';

  @override
  String get outputStageTime => 'Text & timers';

  @override
  String get outputStageMirror => 'Audience view';

  @override
  String get outputStageSong => 'Song sections';

  @override
  String get outputStageSection => 'Current song section';

  @override
  String get outputStageNextSection => 'Next song section';

  @override
  String get outputStageTitle => 'Card title';

  @override
  String get outputTryClock => 'Preview 15:00';

  @override
  String get outputClockExample => '15:00 example · Editor only';

  @override
  String get outputEnableClock =>
      'To show the countdown during a service, turn it on in “Music, background & countdown”';

  @override
  String get outputStageCountdown => 'Segment countdown';

  @override
  String get outputStageVideoLeft => 'Time left in video';

  @override
  String get outputStageContent => 'Slides';

  @override
  String get outputStageCues => 'Notes and cues';

  @override
  String get outputStageTimeList => 'Clocks and timers';

  @override
  String get outputStageScreens => 'Live screen feeds';

  @override
  String outputStageOn(String screen) {
    return 'Only $screen changes';
  }

  @override
  String get outputStageEmpty => 'Choose a layout or add an element';

  @override
  String outputOverlap(String name) {
    return 'This text box overlaps “$name”. Move or resize it.';
  }

  @override
  String get outputStageUnavailable => 'Empty until content is available';

  @override
  String get outputDynamic => 'Show';

  @override
  String get outputDefaultSong => 'Verse 1';

  @override
  String get outputDefaultChorus => 'Chorus';

  @override
  String get outputDefaultLine => 'Let every voice sing together';

  @override
  String get outputExampleTitle => 'Sunday service';

  @override
  String get outputExampleNotes => 'Invite everyone to stand.';

  @override
  String get outputLocked => 'Position and size locked';

  @override
  String get editVerseLayout => 'Verse layout';

  @override
  String get outputSelectTip => 'Drag to reorder. The top layer appears in front.';

  @override
  String get outputMainText => 'Slide text';

  @override
  String get outputPicture => 'Picture or video';

  @override
  String get outputWidth => 'Width';

  @override
  String get outputHeight => 'Height';

  @override
  String get outputLeft => 'From left';

  @override
  String get outputTop => 'From top';

  @override
  String get outputBackground => 'Screen background';

  @override
  String get outputContrast => 'Text readability';

  @override
  String get outputSafe => 'Show safe margins';

  @override
  String get outputHideSafe => 'Hide safe margins';

  @override
  String get outputUnconfirmed => 'Save unconfirmed. Check the connection and retry with this draft.';

  @override
  String get outputPresetConflict => 'This preset changed elsewhere. Reopen it to see the changes.';

  @override
  String get outputResetScreen => 'Restore saved layout';

  @override
  String get outputLayoutReplace => 'A new layout replaces the current one.';

  @override
  String get outputRestoreSaved => 'Review previous layout';

  @override
  String get outputRestoredDraft => 'Review the previous layout. Save the preset to restore it.';

  @override
  String get outputLoadLatest => 'Discard changes and reload';

  @override
  String outputSaved(String name) {
    return 'Preset “$name” saved';
  }

  @override
  String get outputOverview => 'All screens';

  @override
  String get outputOverviewHint => 'Select a screen to edit. Live stays unchanged.';

  @override
  String get outputLoading => 'Loading preview…';

  @override
  String outputFontSubstitution(String font) {
    return 'Missing font · $font';
  }

  @override
  String get outputHiddenSlide => 'Slide hidden';

  @override
  String outputBackTo(String screen) {
    return 'Back to $screen';
  }

  @override
  String get outputShowProgram => 'Preview';

  @override
  String get outputBackToEditor => 'Back to editor';

  @override
  String get graphicHide => 'Hide this graphic';

  @override
  String get outputCustomColour => 'Custom color';

  @override
  String get outputColourHelp => 'Enter a color such as #224466';

  @override
  String get outputHue => 'Hue';

  @override
  String get outputSaturation => 'Saturation';

  @override
  String get outputBrightness => 'Brightness';

  @override
  String get outputShadow => 'Text shadow';

  @override
  String get outputShadowBlur => 'Blur';

  @override
  String get outputShadowX => 'Horizontal offset';

  @override
  String get outputShadowY => 'Vertical offset';

  @override
  String get outputAssetGroup => 'Pictures and shapes';

  @override
  String get outputChooseImage => 'Select picture';

  @override
  String get outputBrowseFile => 'Select local file';

  @override
  String get outputFindImage => 'Find a picture';

  @override
  String get outputEmptyImage => 'No pictures in the media library';

  @override
  String get outputNoImageMatch => 'No pictures match this search';

  @override
  String get outputSelectToReplace => 'Select replacement picture';

  @override
  String get outputChooseBackdrop => 'Choose a picture or video…';

  @override
  String get outputCommonSettings => 'All outputs except Stage';

  @override
  String get outputShowProps => 'Keep graphics on screen across slides';

  @override
  String get outputStagePictureHelp => 'This picture stays on Stage while the preset is active';

  @override
  String get outputShapeFill => 'Fill color';

  @override
  String get outputMediaExample => 'Preview a picture or video';

  @override
  String get outputSampleCard => 'Preview with a card';

  @override
  String get outputSampleFromLibrary => 'Find a card';

  @override
  String get outputExampleOnly => 'Editor preview only';

  @override
  String get outputUseSegmentLogo => 'Allow segment logo';

  @override
  String get outputUseSegmentCountdown => 'Allow segment countdown';

  @override
  String get outputSegmentExplain => 'Set up the logo and countdown in “Music, background & countdown”';

  @override
  String get segExcludedByLayout => 'The card layout hides this layer. Edit the layout to show it.';

  @override
  String get segOverlayFont =>
      'The booth does not have the countdown font. Select another font in Countdown, under Text style.';

  @override
  String get outputPlace => 'Position on screen';

  @override
  String get placeTopLeft => 'Move to top left';

  @override
  String get placeTopCentre => 'Move to top center';

  @override
  String get placeTopRight => 'Move to top right';

  @override
  String get placeMidLeft => 'Move to center left';

  @override
  String get placeMidRight => 'Move to center right';

  @override
  String get placeBottomLeft => 'Move to bottom left';

  @override
  String get placeBottomCentre => 'Move to bottom center';

  @override
  String get placeBottomRight => 'Move to bottom right';

  @override
  String get clipDiscardPrompt => 'Discard playback changes?';

  @override
  String get clipDiscardBody => 'This card will keep its saved settings';

  @override
  String get practiceLesson => 'Exercise';

  @override
  String get practiceAgain => 'Restart this exercise';

  @override
  String get practiceNext => 'Next exercise';

  @override
  String get practiceSongs => 'Start a song and repeat the chorus';

  @override
  String get practiceVerse => 'Insert a Bible verse';

  @override
  String get practiceFile => 'Find a missing image';

  @override
  String get practiceLayout => 'Center the lyrics';

  @override
  String get practiceRestart => 'Start the second service';

  @override
  String get practiceVerseHint => 'Search for Yohanes 11:35. Press Enter to add the verse.';

  @override
  String get practiceVerseReady => 'The verse is next. Press Space to show it.';

  @override
  String get practiceVerseShown => 'Yohanes 11:35 is on the practice screen';

  @override
  String get practiceFileHint => 'Choose Find file to replace the missing image';

  @override
  String get practiceFileUse => 'Use Welcome.png';

  @override
  String get practiceFileSample => 'This file is in the practice folder. Only this card will change.';

  @override
  String get practiceFileDone => 'The sample image is ready. The rundown passed the check.';

  @override
  String get practiceLayoutHint => 'Drag the lyrics to the center or choose Position on screen';

  @override
  String get practiceLayoutReady => 'Choose Apply to save the new position';

  @override
  String get practiceLayoutDone => 'The lyrics are centered on the practice screen';

  @override
  String get practiceRestartHint => 'Clear the screens with F1';

  @override
  String get practiceResetHint => 'Choose Start again to reset the rundown';

  @override
  String get practiceResetReady => 'The first song is ready. Press Space to start the second service.';

  @override
  String get practiceRestartDone => 'The second service started on the first slide';

  @override
  String get practiceBoothLive => 'The booth is live. Practice has stopped.';

  @override
  String get practiceSearchHelp => 'The practice search contains Yohanes 11:35';

  @override
  String get practiceDisplay => 'Practice screen';

  @override
  String get practiceClosing => 'Closing song';

  @override
  String get practiceOpening => 'Opening song';

  @override
  String get practiceStage => 'Follow this step';

  @override
  String get rdNextDay => 'The end time is on the following day. Check both times before you save.';

  @override
  String rdDuration(String length) {
    return 'Service length · $length';
  }

  @override
  String rdHours(String value) {
    return '$value h';
  }

  @override
  String rdMinutes(String value) {
    return '$value min';
  }

  @override
  String get segServiceStart => 'Follow the service start time';

  @override
  String get segServiceClock => 'Service start (hh:mm)';

  @override
  String get segServiceHelp => 'If the service time changes, this countdown follows it';

  @override
  String get segServiceUpdate => 'Saving also changes the start time for this service';

  @override
  String get segTemplateClock => 'Each service uses its own start time. The preview uses a sample duration.';

  @override
  String get segClockNeeded => 'Set the service start time to show this countdown';

  @override
  String get segClockMissing => 'Start time missing';

  @override
  String get rdUnscheduled => 'Scheduled countdowns stay off until you set the start time';

  @override
  String get segClockChanged =>
      'The service start time changed. Open “Music, background & countdown” again to see the new time.';

  @override
  String healthOutputVideo(String name) {
    return 'Video can stutter on $name';
  }

  @override
  String healthOutputVideoEffect(String percent) {
    return 'myPresenter missed up to $percent% of the frames per screen in the last 20 seconds.';
  }

  @override
  String get healthOutputVideoSteps =>
      'Check the picture at the receiver.\nClose apps that the service does not use.\nCheck again after 20 seconds.';

  @override
  String get healthOutputVideoHint => 'Video can stutter. Open Readiness for details.';

  @override
  String receiverVideoLoss(String percent) {
    return 'Skipped frames · $percent%';
  }

  @override
  String healthOutputGap(String name) {
    return 'Audio interrupted on $name';
  }

  @override
  String healthOutputGapEffect(String ms) {
    return 'The sender skipped up to $ms ms of audio.';
  }

  @override
  String get healthOutputGapSteps =>
      'Check the sound at the receiver.\nIf the sound cuts out again, close apps that the service does not use.\nThis warning clears after 1 minute without another interruption.';

  @override
  String get healthOutputGapHint => 'Audio interrupted. Open Readiness for details.';

  @override
  String get receiverPanel => 'Screen receivers';

  @override
  String receiverCheck(String name) {
    return 'Check the receiver for $name';
  }

  @override
  String get receiverMissingHelp =>
      'Start vMix, or select this source on the TV. You can leave a spare screen as it is.';

  @override
  String receiverGap(String ms) {
    return 'Audio gap · $ms ms';
  }

  @override
  String get receiverLive => 'On air at the receiver';

  @override
  String get receiverPreview => 'Preview at the receiver';

  @override
  String get planCheckAtBooth =>
      'Check the rundown on the booth computer. This booth does not support checks from the browser.';

  @override
  String get planCheckMonitor => 'To check the rundown, ask the booth operator or take browser control.';

  @override
  String get planCheckFilesLive => 'Check files';

  @override
  String get planCheckWaitLive => 'On air, only files and library items are checked';

  @override
  String get planCheckAfterLive => 'The files are checked. Only the slide layouts wait until the service ends.';

  @override
  String get planRecheckFiles => 'Check files again';

  @override
  String get readySlidesPending => 'Slide layouts not checked';

  @override
  String clipSeconds(String time) {
    return '$time s';
  }

  @override
  String liveScreenHide(String screen) {
    return 'Hide picture on $screen';
  }

  @override
  String liveScreenShow(String screen) {
    return 'Show current picture on $screen';
  }

  @override
  String get livePictureOnly => 'Audio continues';

  @override
  String get libraryMotionPreview => 'Play preview';

  @override
  String get librarySeekHint => 'Select a point to preview it. Press Space to play or pause.';

  @override
  String get lyricScopeWordsHint => 'Compare the lyrics with available references';

  @override
  String get lyricScopeSlidesHint => 'Suggest a new slide if the lyrics do not fit';

  @override
  String get bibleSearch => 'Find Scripture';

  @override
  String get bibleSearchHint => 'Reference or verse text';

  @override
  String get biblePreview => 'Preview slides';

  @override
  String get bibleSearchResults => 'Results';

  @override
  String get bibleSplitAcross => 'Split into slides';

  @override
  String get rundownText => 'Text';

  @override
  String get rundownTextHint => 'Type or paste text';

  @override
  String get libraryLiturgy => 'Liturgy';

  @override
  String get lyricLanguages => 'Lyric languages';

  @override
  String get lyricAddTranslation => 'Add translation';

  @override
  String get lyricTranslate => 'Translation';

  @override
  String get lyricLead => 'Main';

  @override
  String get lyricTranslationPlace => 'Translation';

  @override
  String get lyricBelow => 'Below main';

  @override
  String get lyricAbove => 'Above main';

  @override
  String get lyricSung => 'Sung in';

  @override
  String get lyricFormat => 'Format';

  @override
  String get lyricSingle => 'One language';

  @override
  String get lyricMulti => 'Multilingual';

  @override
  String get lyricMultiExample => 'Multilingual example';

  @override
  String lyricExamplePairs(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count pairs', one: '1 pair');
    return '$_temp0';
  }

  @override
  String get lyricFindGap => 'Find empty line';

  @override
  String get lyricTwoScreens => 'Show both screens';

  @override
  String get lyricEnlarge => 'Enlarge one screen';

  @override
  String get lyricSaveUnconfirmed => 'The booth hasn’t confirmed the lyrics. Save your open draft again to check.';

  @override
  String get lyricDiscardTitle => 'Discard the lyric draft?';

  @override
  String get lyricDiscardBody => 'You will lose unsaved lyric changes. The layouts you saved will stay in effect.';

  @override
  String get lyricDiscard => 'Discard lyric draft';

  @override
  String get lyricStyleHelp => 'Lyric changes apply to all cards that use this song';

  @override
  String get lyricMoreLang => 'Add language';

  @override
  String get lyricPasteColumn => 'Paste lyrics';

  @override
  String get lyricLinesHelp =>
      'Paste one line for each lyric line. The app skips blank lines and section names in brackets.';

  @override
  String get lyricPaired => 'All lines paired';

  @override
  String lyricRemaining(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lines missing',
      one: '1 line missing',
    );
    return '$_temp0';
  }

  @override
  String lyricField(String name, int line) {
    return '$name line $line';
  }

  @override
  String lyricLineCount(int total, int lines) {
    return '$total of $lines lines';
  }

  @override
  String get lyricCheckLanguage => 'Select the language of this column';

  @override
  String lyricDetected(String name) {
    return 'Detected · $name';
  }

  @override
  String songLanguage(String code) {
    String _temp0 = intl.Intl.selectLogic(code, {
      'id': 'Indonesian',
      'en': 'English',
      'zh': 'Chinese',
      'af': 'Afrikaans',
      'bbc': 'Batak Toba',
      'ceb': 'Cebuano',
      'cs': 'Czech',
      'da': 'Danish',
      'de': 'German',
      'es': 'Spanish',
      'fi': 'Finnish',
      'fil': 'Filipino',
      'fr': 'French',
      'hi': 'Hindi',
      'hu': 'Hungarian',
      'it': 'Italian',
      'ja': 'Japanese',
      'jv': 'Javanese',
      'ko': 'Korean',
      'la': 'Latin',
      'ms': 'Malay',
      'nia': 'Nias',
      'nl': 'Dutch',
      'no': 'Norwegian',
      'pl': 'Polish',
      'pt': 'Portuguese',
      'ro': 'Romanian',
      'ru': 'Russian',
      'su': 'Sundanese',
      'sv': 'Swedish',
      'sw': 'Swahili',
      'ta': 'Tamil',
      'th': 'Thai',
      'uk': 'Ukrainian',
      'vi': 'Vietnamese',
      'yo': 'Yoruba',
      'zu': 'Zulu',
      'other': '$code',
    });
    return '$_temp0';
  }

  @override
  String get lyricNoSave => 'Save after the song leaves the screen';

  @override
  String get lyricKeepPages => 'Keep song slides';

  @override
  String get lyricOnePair => '1 pair per slide';

  @override
  String get lyricTwoPairs => 'Up to 2 pairs per slide';

  @override
  String lyricSourcePage(int n) {
    return 'Lyric slide $n';
  }

  @override
  String get lyricPaging => 'Slide breaks';

  @override
  String lyricRemoveTitle(String name) {
    return 'Remove the “$name” column?';
  }

  @override
  String get lyricRemoveDetails => 'All slides will use the other languages after you save';

  @override
  String get lyricRemove => 'Remove language';

  @override
  String lyricCardPages(int source, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      source,
      locale: localeName,
      other: '$source lyric slides',
      one: '1 lyric slide',
    );
    String _temp1 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count slides', one: '1 slide');
    return 'All screens · $_temp0 · $_temp1 on this card';
  }

  @override
  String lyricShared(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count slides', one: '1 slide');
    return 'All screens · $_temp0';
  }

  @override
  String get lyricFitBox => 'The text shrinks to fit. Make the box taller to use larger text.';

  @override
  String get lyricWrongLanguage => 'Another column uses this language.';

  @override
  String get planSung => 'Sung in';

  @override
  String get valueNone => 'Not chosen';

  @override
  String get planSungTip =>
      'Sung in. Saves the language on this card. The lyrics on the screens stay the same. Select a different language to change it.';

  @override
  String get planLanguageCheck => 'The display uses a different main language. Check the lyrics.';

  @override
  String get planReading => 'Reading text';

  @override
  String get planPrepareReading => 'Prepare slides';

  @override
  String get planUseReading => 'Save to card';

  @override
  String get planReadingChanged => 'The reading or card changed. Check the latest text from myPlan.';

  @override
  String get readingEdit => 'Edit liturgy';

  @override
  String get readingSplit => 'Split for Broadcast';

  @override
  String get readingOutput => 'Broadcast output';

  @override
  String get readingHint =>
      'Press Enter for a new line. A blank line or a change of speaker starts a new Audience slide.';

  @override
  String readingPage(int page) {
    return 'Audience slide $page';
  }

  @override
  String readingPart(int part, int count) {
    return 'Part $part of $count';
  }

  @override
  String readingParts(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count parts', one: '1 part');
    return '$_temp0';
  }

  @override
  String readingPosition(int page, int part, int count) {
    return 'Slide $page · Part $part/$count';
  }

  @override
  String readingKeep(int page) {
    return 'Audience stays on slide $page';
  }

  @override
  String get readingChange => 'Both screens change';

  @override
  String readingSummary(int pages, int parts) {
    String _temp0 = intl.Intl.pluralLogic(
      pages,
      locale: localeName,
      other: '$pages Audience slides',
      one: '1 Audience slide',
    );
    String _temp1 = intl.Intl.pluralLogic(parts, locale: localeName, other: '$parts parts', one: '1 part');
    return '$_temp0 · $_temp1';
  }

  @override
  String readingPreviewPart(int part) {
    return 'Preview part $part';
  }

  @override
  String get readingNoTarget => 'Select an available Broadcast output';

  @override
  String get readingUnavailable => 'Add Broadcast in Outputs to split the reading';

  @override
  String get readingLocked => 'Save changes after this reading leaves the screen';

  @override
  String get readingEnd => 'End of Audience slide';

  @override
  String get readingTip => 'Choose the number of lines in each part. The rest stay on this slide.';

  @override
  String get readingOneLine => 'Press Enter in the text to start another line';

  @override
  String get readingEditLine => 'Go to text';

  @override
  String get readingNextPart => 'Next part';

  @override
  String get readingPreviousPart => 'Previous part';

  @override
  String get readingStart => 'Type or paste the text to see its parts';

  @override
  String get readingSubtitle => 'In Live, press Space to advance one part';

  @override
  String get readingMissing => 'Broadcast output unavailable. Check Outputs.';

  @override
  String readingLines(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count lines', one: '1 line');
    return '$_temp0';
  }

  @override
  String get readingPartsTab => 'Broadcast parts';

  @override
  String get readingNext => 'Next';

  @override
  String get readingFinish => 'End of reading';

  @override
  String readingCount(int page, int part) {
    return 'Lines in part $page.$part';
  }

  @override
  String get readingStep => 'Space · Next part';

  @override
  String get liturgyNew => 'Create liturgy';

  @override
  String get liturgyTitle => 'Title';

  @override
  String get liturgyText => 'Liturgy text';

  @override
  String get liturgyPaste => 'Paste a creed, prayer, or responsive reading';

  @override
  String get liturgyBreakHint =>
      'Start each part with Leader:, Congregation: or All:. Add a blank line for a new slide.';

  @override
  String get liturgyEmpty => 'Add a creed, prayer or responsive reading';

  @override
  String get liturgyNoMatch => 'No liturgy found';

  @override
  String get liturgySave => 'Save to library';

  @override
  String get planAttachmentAtReference => 'Insert at requested position';

  @override
  String get planAttachmentLockedPosition => 'Template position locked. Select another position.';

  @override
  String get planAttachmentSlideUnavailable => 'Slide unavailable. Select another slide in the reference.';

  @override
  String get planAttachmentSlideOnAir =>
      'Live still has this presentation selected. Switch to another card in Live before you insert the attachment.';

  @override
  String get planAttachmentUse => 'Use in card';

  @override
  String get planAttachmentAfter => 'Add after card';

  @override
  String get planAttachmentPlaced => 'Attachment added';

  @override
  String get planPlacementLabel => 'Placement';

  @override
  String get planPlacementBefore => 'Before';

  @override
  String get planPlacementAfter => 'After';

  @override
  String planPlacementReference(String position, String item, String slide) {
    return '$position $item$slide';
  }

  @override
  String get planPlacementMissing => 'The placement reference is missing.';

  @override
  String get planPlacementOpen => 'Open reference';

  @override
  String get planAttachmentCardChanged => 'Card changed. Reopen it to add the file.';

  @override
  String get cardPresetSaved => 'Display saved';

  @override
  String get cardDisplayNext => 'Shows from the next slide.';

  @override
  String get mediaDisplayNext => 'Saved. Select the media card again in Live.';

  @override
  String get cardPresetOnReturn => 'Saved. The live card changes next time you show it.';

  @override
  String get cardSelect => 'Select cards';

  @override
  String get cardEndSelection => 'End card selection';

  @override
  String get cardSelectHint => 'Select a card. Shift-click selects a range.';

  @override
  String get cardSelectAll => 'Select all';

  @override
  String get selectAllSlides => 'Select all slides';

  @override
  String get selectSlide => 'Select slide';

  @override
  String get deselectSlide => 'Deselect slide';

  @override
  String get copySlideText => 'Copy slide text';

  @override
  String get slidesCopied => 'Text copied';

  @override
  String get slidesCopyFailed => 'Could not copy the text. Try again.';

  @override
  String get cueForNext => 'Cue this slide';

  @override
  String get expandSegment => 'Show segment cards';

  @override
  String get collapseSegment => 'Hide segment cards';

  @override
  String get copyContentText => 'Copy text';

  @override
  String get editStageMessage => 'Edit message before sending';

  @override
  String get selectSameKind => 'Select cards of this type';

  @override
  String get selectCard => 'Select card';

  @override
  String get deselectCard => 'Deselect card';

  @override
  String get openDetails => 'View details';

  @override
  String slidesSelected(int n) {
    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: '$n slides selected', one: '1 slide selected');
    return '$_temp0';
  }

  @override
  String get cardSelectNone => 'Deselect all';

  @override
  String get cardMove => 'Move to segment';

  @override
  String get cardMoveChoose => 'Choose a segment';

  @override
  String cardMoveNamed(String name) {
    return 'Move “$name” to a segment';
  }

  @override
  String get cardMoveHint => 'Move selected cards to the end of a segment';

  @override
  String cardMoved(String name) {
    return 'Moved to $name';
  }

  @override
  String cardMoveToTip(String name) {
    return 'Move to “$name”. Puts the card at the end of that segment. Undo returns the card.';
  }

  @override
  String get cardDisplayPartial => 'Only slides, pictures and videos will change';

  @override
  String get cardDisplayNone => 'Select a slide, picture or video card';

  @override
  String cardCopyFrom(String title) {
    return 'Copy layout from $title';
  }

  @override
  String get cardCopyChoose => 'Copy a card layout…';

  @override
  String cardCopyScope(String title) {
    return 'The layout from “$title” will replace the layouts on the other selected cards. Content and playback stay the same.';
  }

  @override
  String get cardCopyUse => 'Copy layout';

  @override
  String cardBatchTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Change the layout of $count cards?',
      one: 'Change the layout of this card?',
    );
    return '$_temp0';
  }

  @override
  String cardBatchReset(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'This replaces custom layouts on $count cards',
      one: 'This replaces the custom layout on one card',
    );
    return '$_temp0';
  }

  @override
  String cardBatchSaved(int count) {
    return 'Display saved for $count cards';
  }

  @override
  String cardSelectedCount(int n) {
    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: '$n cards selected', one: '1 card selected');
    return '$_temp0';
  }

  @override
  String get cardMixedPresets => 'Mixed display settings';

  @override
  String get cardNoPreset => 'No preset';

  @override
  String get cardCustomize => 'Customize for this card';

  @override
  String get hideBroadcastContent => 'Hide content on Broadcast';

  @override
  String get presetDefaults => 'Defaults by content type';

  @override
  String get presetBack => 'Back to preset';

  @override
  String get presetAutoOn => 'Apply presets automatically';

  @override
  String get presetNew => 'Add preset';

  @override
  String get presetNewName => 'New preset name';

  @override
  String get presetAddLayer => 'Add layer';

  @override
  String get addSlideText => 'Slide text (changes with each slide)';

  @override
  String get addFixedText => 'Fixed text (same on all slides)';

  @override
  String get textBackground => 'Text background';

  @override
  String get textBackgroundHint => 'It goes behind the main text and follows its width and lines.';

  @override
  String get textBackgroundStyle => 'Style';

  @override
  String get textBackgroundBox => 'Box';

  @override
  String get textBackgroundFade => 'Fade';

  @override
  String get textBackgroundLines => 'Per line';

  @override
  String get textBackgroundGlass => 'Glass';

  @override
  String get textBackgroundSides => 'Side space';

  @override
  String get textBackgroundEnds => 'Top and bottom space';

  @override
  String get textBackgroundRemove => 'Remove text background';

  @override
  String get textBackgroundRemoveTip => 'Remove text background. Removes the box behind the text. Ctrl+Z restores it.';

  @override
  String get textBackgroundAdd => 'Add text background';

  @override
  String get textBackgroundAddTip =>
      'Add text background. Puts a dark box behind the text and opens its settings. Ctrl+Z removes it.';

  @override
  String get textBackgroundEdit => 'Edit text background';

  @override
  String get textBackgroundEditTip =>
      'Edit text background. Opens the settings of the box behind the text. Nothing changes until you change a setting.';

  @override
  String get shapeForm => 'Shape';

  @override
  String get shapeRectangle => 'Rectangle';

  @override
  String get shapeEllipse => 'Circle';

  @override
  String get shapeTriangle => 'Triangle';

  @override
  String get shapeRightTriangle => 'Right triangle';

  @override
  String get shapeDiamond => 'Diamond';

  @override
  String get shapePolygon => 'Polygon';

  @override
  String get shapeStar => 'Star';

  @override
  String get shapeArrow => 'Arrow';

  @override
  String get shapeDoubleArrow => 'Double arrow';

  @override
  String get shapeChevron => 'Chevron';

  @override
  String get shapeCross => 'Plus';

  @override
  String get shapeHeart => 'Heart';

  @override
  String get shapeBubble => 'Speech bubble';

  @override
  String get shapeLine => 'Line';

  @override
  String get shapeSides => 'Sides';

  @override
  String get shapePoints => 'Points';

  @override
  String get shapeDepth => 'Point depth';

  @override
  String get shapeCorner => 'Corner radius';

  @override
  String get shapeThickness => 'Thickness';

  @override
  String get shapeFill => 'Fill';

  @override
  String get shapeFillColour => 'Color';

  @override
  String get shapeGradient => 'Gradient';

  @override
  String get shapeNoFill => 'None';

  @override
  String get shapeGradientEnd => 'End color';

  @override
  String get shapeGradientKind => 'Type';

  @override
  String get shapeLinear => 'Linear';

  @override
  String get shapeRadial => 'Radial';

  @override
  String get shapeAngle => 'Direction';

  @override
  String get shapeLineStyle => 'Line style';

  @override
  String get shapeSolid => 'Solid';

  @override
  String get shapeDashed => 'Dashes';

  @override
  String get shapeDotted => 'Dots';

  @override
  String get shapeRotation => 'Rotation';

  @override
  String get shapeFlipH => 'Flip horizontally';

  @override
  String get shapeFlipHTip =>
      'Flip horizontally. Turns the shape over from left to right. Press the button again to restore it.';

  @override
  String get shapeFlipV => 'Flip vertically';

  @override
  String get shapeFlipVTip =>
      'Flip vertically. Turns the shape over from top to bottom. Press the button again to restore it.';

  @override
  String get shapeEffects => 'Effects';

  @override
  String get shapeShadow => 'Shadow';

  @override
  String get shapeSoften => 'Soft edges';

  @override
  String get presetSlideText => 'Slide text';

  @override
  String get presetFixedText => 'Fixed text';

  @override
  String get presetTextSource => 'Text source';

  @override
  String get presetVerse => 'Verse text';

  @override
  String get presetReference => 'Verse reference';

  @override
  String get presetOpacity => 'Opacity';

  @override
  String get presetLayers => 'Layers';

  @override
  String get presetMoveBack => 'Move layer back';

  @override
  String get presetMoveFront => 'Move layer forward';

  @override
  String get liveLyricsDraft => 'Lyric draft';

  @override
  String get liveLyricsProtected => 'Changes to the live slide stay off the screens until you select Apply to Live';

  @override
  String get liveLyricsPending => 'This draft is not on air';

  @override
  String get liveDraftPreview => 'Draft, not on air yet';

  @override
  String get liveLyricsOnAir => 'On air now';

  @override
  String get liveLyricsOffAir => 'These lyrics are no longer live';

  @override
  String get liveLyricsApply => 'Apply to Live';

  @override
  String get liveLyricsDefer => 'Save without showing';

  @override
  String get liveLyricsDeferHint =>
      'Keep the current words on screen. Select the slide again or advance to use the new lyrics.';

  @override
  String get liveLyricsSave => 'Save changes';

  @override
  String get quickLyricsInsert => 'Insert slide';

  @override
  String quickLyricsAfter(String slide) {
    return 'After $slide';
  }

  @override
  String get quickLyricsRepeat => 'Changes apply to every repeat of this section';

  @override
  String get quickLyricsAuto => 'Changes save automatically';

  @override
  String get quickLyricsMissing => 'This lyric slide is unavailable.';

  @override
  String get quickLyricsReadOnly => 'You can view these lyrics. Only the operator can edit them.';

  @override
  String get quickLyricsBlank => 'Enter lyrics to save this slide';

  @override
  String get quickLyricsOffline => 'The booth is offline. Keep this draft open.';

  @override
  String get quickLyricsFailed => 'Could not save these lyrics. Your draft is still here.';

  @override
  String get quickLyricsLoading => 'Loading lyrics…';

  @override
  String get liveAddMissing => 'The original segment is no longer available. Check the rundown.';

  @override
  String get liveMediaMoved =>
      'The target card moved or was removed. Close this panel and choose the destination again.';

  @override
  String get liveAddWaiting => 'Wait for the file transfer to finish';

  @override
  String get liveAddSong => 'Add song';

  @override
  String get liveAddText => 'Add text';

  @override
  String get liveInsertAfter => 'Insert slide after this one';

  @override
  String liveAddTo(String name) {
    return 'Add to $name';
  }

  @override
  String get liveEditNext => 'Next slide while editing';

  @override
  String get liveAddTitle => 'Song title (optional)';

  @override
  String get deckReview => 'Review file';

  @override
  String get deckNewCopy => 'Replace file';

  @override
  String get deckReference => 'Replace from library';

  @override
  String get deckBefore => 'Current card';

  @override
  String get deckRangeStart => 'First page';

  @override
  String get deckRangeEnd => 'Last page';

  @override
  String deckPageLabel(String n) {
    return 'Page $n';
  }

  @override
  String get deckReviewRange => 'Select the new page range before you replace the file';

  @override
  String get deckReviewLive => 'Saving the revision keeps the current slide on air.';

  @override
  String get deckReviewSaved => 'Card updated';

  @override
  String get deckRisks => 'Pages to check';

  @override
  String get deckComplex =>
      'Check text styles, objects and builds against the original. The output uses a still picture.';

  @override
  String get deckWrap => 'Check for missing characters and text outside the box';

  @override
  String get deckUnverified =>
      'The booth rendered this file. Compare it with a PDF from the speaker to check the layout.';

  @override
  String get deckFixText => 'Correct text';

  @override
  String get deckFixParagraph => 'Paragraph';

  @override
  String deckCorrections(String n) {
    return 'Text changes ($n)';
  }

  @override
  String get deckDiscardCorrections => 'Close without saving the last changes? Saved changes will remain in the file.';

  @override
  String deckInvalidParagraph(String page) {
    return 'Check the text on page $page. Enter a short paragraph on one line.';
  }

  @override
  String get deckRestoreParagraph => 'Restore original paragraph';

  @override
  String get deckNoFontChoice => 'No suitable replacement. Import a PDF from the speaker.';

  @override
  String get deckFixNote => 'Missing fonts · Select replacements.';

  @override
  String deckCorrectPage(String n) {
    return 'Text on page $n';
  }

  @override
  String get slideNewPage => 'New version';

  @override
  String slideTakeRevision(int number) {
    return 'The previous version is on air. Select slide $number to update.';
  }

  @override
  String get deckTakeRevision => 'The previous version is on air. Select a page or press Space to use the copy.';

  @override
  String get deckChooseRevision => 'The previous file is on air. Select a page from the new file to continue.';

  @override
  String get deckSourceAgain => 'Import the original PPTX again to correct the text or fonts';

  @override
  String get deckAmbiguous => 'Cannot apply the correction to this paragraph. Use the original file or a PDF.';

  @override
  String deckIssuePage(String n) {
    return 'Check page $n';
  }

  @override
  String get deckLabelNew => 'Revision';

  @override
  String get deckResetReview => 'Back to current file';

  @override
  String motionPair(String first, String second) {
    return '$first and $second';
  }

  @override
  String motionCount(int count) {
    return '$count screens';
  }

  @override
  String get songAuto => 'Automatic';

  @override
  String get songOutputs => 'Output settings';

  @override
  String songSaveHint(String name) {
    return '$name · Select to save on this card for the audience';
  }

  @override
  String songDraftHint(String name) {
    return '$name · Select to preview on this screen';
  }

  @override
  String songMoodHint(String name) {
    return '$name · myPresenter chooses the animation for each slide.';
  }

  @override
  String songEffectHint(String name) {
    return '$name · Select to use this effect in the preview';
  }

  @override
  String get songSampleStart => 'Sing with';

  @override
  String get songSampleWord => 'joy';

  @override
  String get songSampleOld => 'love';

  @override
  String get songSearch => 'Find a background';

  @override
  String get songDraftTip => 'Background. Opens the backgrounds for this screen. Press Esc to return without a change.';

  @override
  String songPickTip(String name) {
    return '$name. Saves this background on the song card for the audience screen. Select Undo to restore the previous background.';
  }

  @override
  String songDraftPickTip(String name) {
    return '$name. Changes the background in the preview of this screen. Select Undo to restore the previous background.';
  }

  @override
  String get songFileTip =>
      'File. Opens your pictures and videos for this screen. Press Esc to return without a change.';

  @override
  String songCardTip(String name) {
    return '$name. Your next change applies to all slides on this card. You can select a single slide instead.';
  }

  @override
  String songSlideTip(String name) {
    return '$name. Your next change applies each time this slide appears. Select the card to change all slides.';
  }

  @override
  String get songAnimationTip =>
      'Lyric animation. Opens the text effects for the selected screen. Close this section to hide the controls.';

  @override
  String get songByMood => 'By mood';

  @override
  String get songByAnimation => 'Fixed animation';

  @override
  String get songAccentTip =>
      'Highlight words. Sets the effect for specific words on this screen. Select Off to remove the effect.';

  @override
  String get songFlowTip =>
      'When lyrics change. Sets how one slide changes to the next on this screen. Select Off to remove the effect.';

  @override
  String get songEntryTip =>
      'How lyrics appear. Shows moods and fixed animations for this screen. Select Undo to restore the previous choice.';

  @override
  String songFilePriority(String name) {
    return '“$name” takes priority over other backgrounds on this slide.';
  }

  @override
  String get songRemoveCardFile => 'Remove the card background file';

  @override
  String get songSlidePriority => 'This slide has its own background. Change it in the slide layout.';

  @override
  String songFixed(String name) {
    return 'This slide uses the card background “$name”. Select the card to change it.';
  }

  @override
  String get songScope => 'Background and animation for';

  @override
  String get songScopeBackground => 'Background for';

  @override
  String get songScopeMotion => 'Animation for';

  @override
  String get songAnimation => 'Lyric animation';

  @override
  String songAlpha(String screen) {
    return '$screen shows lyrics without a background. You can change this in Outputs on the booth computer.';
  }

  @override
  String get songAlphaTip =>
      'Output settings. Opens the settings for the audience screen. Close the settings without Apply to cancel.';

  @override
  String get songFile => 'File…';

  @override
  String get songUpdateCore => 'Update myPresenter on the booth computer to use moving backgrounds and song moods.';

  @override
  String get songPhrase => 'Select the first and last words';

  @override
  String get songAccent => 'Highlight words';

  @override
  String get songFlow => 'When lyrics change';

  @override
  String get songReset => 'Reset word effects and transitions';

  @override
  String get songResetTip =>
      'Reset word effects and transitions. Restores the default word effects and transitions on this screen. Select Undo to restore your changes.';

  @override
  String get songWordTip =>
      'Select word. Adds an accent to this slide on the selected screens. Select the word again to clear the accent.';

  @override
  String songGuide(String scope) {
    return 'To choose the words, select a slide in “$scope”.';
  }

  @override
  String get songNoScene => 'The selected background takes priority.';

  @override
  String get songProtected => 'This output keeps its transparent background.';

  @override
  String get songRestore => 'Follow song mood';

  @override
  String get songProfile => 'Background and lyric animation';

  @override
  String get songDisable => 'Disable automatic motion';

  @override
  String get songProfile1 => 'Intimate worship';

  @override
  String get songProfile2 => 'Prayer and surrender';

  @override
  String get songProfile3 => 'Majestic worship';

  @override
  String get songProfile4 => 'Hymn and reverence';

  @override
  String get songProfile5 => 'Joyful praise';

  @override
  String get songProfile6 => 'Gospel celebration';

  @override
  String get songProfile7 => 'Victory and triumph';

  @override
  String get songProfile8 => 'Acoustic and unplugged';

  @override
  String get songProfile9 => 'Soaking worship';

  @override
  String get songProfile10 => 'Build to climax';

  @override
  String get songAccent1 => 'Glow';

  @override
  String get songAccent2 => 'Bring into focus';

  @override
  String get songAccent3 => 'Enlarge briefly';

  @override
  String get songAccent4 => 'Light sweep';

  @override
  String get songAccent5 => 'Show earlier';

  @override
  String get songAccent6 => 'Lift slightly';

  @override
  String get songFlow1 => 'Keep matching words';

  @override
  String get songFlow2 => 'Replace changed lines';

  @override
  String get songFlow3 => 'Fade together';

  @override
  String get songFlow4 => 'Zoom in';

  @override
  String get songFlow5 => 'Hold previous words';

  @override
  String get songFlow6 => 'Slide up';

  @override
  String get songChangeEntry => 'How lyrics appear';

  @override
  String get songMotionSuggestion => 'Suggested motion';

  @override
  String get songAutoEffect => 'Automatic entrance';

  @override
  String get motionLightSweep => 'Sweep of light';

  @override
  String get motionRadiant => 'Worship · Radiant';

  @override
  String get motionUnveilLines => 'Open from the center';

  @override
  String get motionHopeful => 'Worship · Hopeful';

  @override
  String get motionCurtainLines => 'Rise behind a mask';

  @override
  String get motionDawn => 'Worship · Dawn';

  @override
  String get motionGatherLines => 'Close letter spacing';

  @override
  String get motionSpacious => 'Worship · Spacious';

  @override
  String get motionCascadeLetters => 'Falling letters';

  @override
  String get motionRain => 'Worship · Rain';

  @override
  String get motionSwingWords => 'Swing by word';

  @override
  String get motionPlayful => 'Gospel · Playful';

  @override
  String get motionBounceWords => 'Bounce by word';

  @override
  String get motionGroove => 'Gospel · Groove';

  @override
  String get motionFoldWords => 'Unfold by word';

  @override
  String get motionConfident => 'Gospel · Confident';

  @override
  String get motionScatterLetters => 'Scattered letters';

  @override
  String get motionSparkle => 'Gospel · Sparkle';

  @override
  String get motionElasticLines => 'Stretch by line';

  @override
  String get motionCarousel => 'Vertical scroll';

  @override
  String get motionAround => 'Opacity of lyrics above and below';

  @override
  String get motionAroundResetTip =>
      'Reset opacity. Sets the opacity of the lyrics above and below back to the default. Ctrl+Z restores your value.';

  @override
  String get motionCarouselHint => 'Vertical scroll · Each slide moves up. You also see the lyrics before and after.';

  @override
  String get motionCarouselAloneHint => 'Vertical scroll · Each slide moves up. Broadcast shows one lyric at a time.';

  @override
  String get motionTriumphant => 'Gospel · Triumphant';

  @override
  String get motionEffect => 'Entrance';

  @override
  String get motionFocusLetters => 'Focus by letter';

  @override
  String get motionFocusWords => 'Focus by word';

  @override
  String get motionPopWords => 'Pop by word';

  @override
  String get motionWaveLetters => 'Letter wave';

  @override
  String get motionSlideLines => 'Slide in from alternating sides';

  @override
  String get motionZoomLines => 'Zoom in by line';

  @override
  String get motionReflective => 'Worship · Reflective';

  @override
  String get motionPeaceful => 'Worship · Peaceful';

  @override
  String get motionReverent => 'Worship · Reverent';

  @override
  String get motionGentle => 'Worship · Gentle';

  @override
  String get motionMajestic => 'Worship · Majestic';

  @override
  String get motionPrayer => 'Worship · Prayer';

  @override
  String get motionJoyful => 'Gospel · Joyful';

  @override
  String get motionCelebration => 'Gospel · Celebration';

  @override
  String get motionDynamic => 'Gospel · Dynamic';

  @override
  String get motionBold => 'Gospel · Bold';

  @override
  String get motionBright => 'Gospel · Bright';

  @override
  String get motionSongPreset => 'Song preset';

  @override
  String get motionThisCard => 'This song card';

  @override
  String motionSlide(int number) {
    return 'Slide $number';
  }

  @override
  String get motionFollowSlide => 'Follow shared slide animation';

  @override
  String get motionFollowCard => 'Follow song card';

  @override
  String get motionFollowPreset => 'Follow song preset';

  @override
  String get motionSharedScreens => 'Screens without a separate effect';

  @override
  String get motionStageOnly => 'With an entrance, only the current lyric moves.';

  @override
  String motionActive(String screen, String source) {
    return 'Next on $screen · $source';
  }

  @override
  String motionTargets(String screens) {
    return 'Applies to $screens';
  }

  @override
  String get motionExcluded => 'All screens have their own settings for this slide.';

  @override
  String get motionRepeat => 'This also applies when the slide repeats.';

  @override
  String get motionImmediate => 'Show immediately';

  @override
  String get motionScope => 'Apply animation to';

  @override
  String get motionShared => 'Default animation';

  @override
  String motionOwn(String name) {
    return 'Only $name';
  }

  @override
  String get motionAdaptive => 'Shorten for dense lyrics';

  @override
  String get motionStyle => 'Try a style';

  @override
  String get motionSharedPreview => 'Default';

  @override
  String get motionHere => 'This screen';

  @override
  String get confidenceNext => 'Next card title';

  @override
  String get confidenceHost => 'Host';

  @override
  String get confidenceSpeaker => 'Speaker';

  @override
  String get confidenceLeader => 'Worship leader';

  @override
  String get recoveryOffer => 'Resume session';

  @override
  String recoveryTime(String time) {
    return 'Last shown at $time';
  }

  @override
  String get recoveryInspect => 'Check the last slide before you continue. No audio or video starts here.';

  @override
  String get recoveryChanged => 'The content or playing order has changed. Select the correct slide in Live.';

  @override
  String get recoveryMissing => 'The source is unavailable. Check this card in Readiness.';

  @override
  String get recoveryCheckOutputs => 'Check the hidden outputs before you resume';

  @override
  String get recoveryPrep => 'Cue this slide';

  @override
  String get recoveryReady => 'Slide cued. Press Space to show it.';

  @override
  String get recoveryDismiss => 'Dismiss';

  @override
  String recoveryAgain(String n) {
    return 'Repeat $n';
  }

  @override
  String get graphicTitle => 'Speaker name or sermon point';

  @override
  String get graphicPerson => 'Speaker name';

  @override
  String get graphicSermon => 'Sermon point';

  @override
  String get graphicRole => 'Role or title (optional)';

  @override
  String get graphicNote => 'Supporting line (optional)';

  @override
  String graphicOn(String name) {
    return 'Show on $name';
  }

  @override
  String get graphicTime => 'Show for';

  @override
  String get graphicDurationCustom => 'Other duration…';

  @override
  String get graphicDurationBounds => 'Duration (1–600 s)';

  @override
  String get graphicTimeInvalid => 'Enter a duration from 1 to 600 seconds.';

  @override
  String get graphicDurationUndo => 'Return to duration options';

  @override
  String get graphicHold => 'Until hidden';

  @override
  String get graphicKeep => 'Save draft';

  @override
  String get graphicStyle => 'Text to show';

  @override
  String get graphicTooLong => 'Shorten the text to keep it readable';

  @override
  String graphicSeconds(String n) {
    return '$n s';
  }

  @override
  String get graphicOutput => 'Destination screen';

  @override
  String monitorOpenWindow(String name) {
    return 'Open $name in a window';
  }

  @override
  String get monitorPinned => 'Keep on top';

  @override
  String get monitorFull => 'Full screen';

  @override
  String get monitorReturn => 'Exit full screen';

  @override
  String monitorClosed(String time) {
    return 'Connection lost · last frame $time';
  }

  @override
  String get monitorNoFrame => 'Waiting for the first frame';

  @override
  String get monitorBlocked => 'Allow pop-ups to open the monitor';

  @override
  String get graphicHeadline => 'Title';

  @override
  String get graphicWrap => 'Split into two lines';

  @override
  String get graphicDark => 'Dark';

  @override
  String get graphicLight => 'Light';

  @override
  String get graphicBehind => 'Preview background';

  @override
  String get graphicBehindTip =>
      'Preview background. Changes only the background in this preview. Select the previous background to restore it.';

  @override
  String get graphicPrepare => 'Prepare sermon point';

  @override
  String get graphicChanged => 'The graphic changed. Check the live screen.';

  @override
  String get graphicMissing => 'Select an available output';

  @override
  String get graphicSaved => 'Graphic ready in Live tools';

  @override
  String recoveryMatch(String n) {
    return 'Possible match · page $n. Check the updated text in Edit.';
  }

  @override
  String get recoveryActive => 'The booth has moved on. Check the live position.';

  @override
  String get recoveryRetry => 'The booth did not confirm the position. Try again.';

  @override
  String get standby => 'Logo or black screen';

  @override
  String get standbyShowLogo => 'Show the logo';

  @override
  String get standbyShowBlack => 'Show a black screen';

  @override
  String get standbyKeywords => 'logo black blank break standby';

  @override
  String get standbyLogo => 'Logo';

  @override
  String get standbyBlack => 'Black screen';

  @override
  String get standbyUseBlack => 'Use black';

  @override
  String get standbyPicture => 'Logo on the screens';

  @override
  String standbyTipOn(String label, String key) {
    return '$label is on. Press $key to show the same slide again. A slide that you select also ends it.';
  }

  @override
  String standbyTipLogo(String key) {
    return 'Logo ($key). Shows the logo on all screens except Stage, which keeps the lyrics and timers. Press $key again to show the same slide.';
  }

  @override
  String standbyTipBlack(String key) {
    return 'Black screen ($key). All screens except Stage turn black, and Stage keeps the lyrics and timers. Press $key again to show the same slide.';
  }

  @override
  String get laptopCard => 'Speaker\'s laptop';

  @override
  String get laptopOpen => 'On the laptop, open';

  @override
  String get laptopCode => 'Code';

  @override
  String get laptopWaiting => 'Waiting for the laptop';

  @override
  String get laptopConnecting => 'Connecting…';

  @override
  String get laptopConnected => 'Laptop connected';

  @override
  String laptopFps(int fps) {
    return '$fps fps';
  }

  @override
  String get laptopSound => 'with sound';

  @override
  String get laptopNoSound => 'no sound';

  @override
  String get laptopNoCode => 'No code yet. Check Booth access and the internet connection.';

  @override
  String get laptopStageOn => 'Show the code on Stage';

  @override
  String get laptopStageOff => 'Remove the code from Stage';

  @override
  String laptopStageText(String page, String code) {
    return 'Laptop: $page · code $code';
  }

  @override
  String get laptopDisconnect => 'Disconnect laptop';

  @override
  String get laptopDisconnectTip => 'The speaker can connect again with the same code';

  @override
  String get laptopDisconnectTitle => 'Disconnect the laptop?';

  @override
  String get laptopDisconnectLive =>
      'The laptop is on air. The screens keep its last picture until you take another card.';

  @override
  String get readyLaptopNoCode => 'The speaker\'s laptop cannot connect yet. Check Booth access.';

  @override
  String get laptopNoCodeShort => 'No code yet';

  @override
  String get laptopNoAccess => 'No code yet. In Booth access, turn on Allow remote access.';

  @override
  String get laptopNoGateway =>
      'No code yet: the booth computer is not connected to the internet. Check its connection.';

  @override
  String get laptopGettingCode => 'Getting a code…';

  @override
  String get cancelTip => 'Cancel. Closes without saving. Nothing changes.';

  @override
  String get closeTip => 'Close. Closes this panel. Nothing is lost.';

  @override
  String get tryAgainTip => 'Try again. Repeats the step that failed. Nothing else changes.';

  @override
  String get clearSearchTip => 'Clear search. Empties the search box. Nothing is deleted.';

  @override
  String get undoTip => 'Undo. Reverses your last change.';

  @override
  String get redoTip => 'Redo. Makes the change that you reversed again.';

  @override
  String get emergencyTip => 'Emergency. Opens Help at the emergency steps. The screens do not change.';

  @override
  String get clearBackgroundTip =>
      'Clear background. Takes the background picture or video off the screens. Press F3 again to restore it.';

  @override
  String get liveBackgroundOff => 'Background off';

  @override
  String get liveBackgroundOffTip =>
      'Background off. Shows the background on the screens again. Press F3 to take it off again.';

  @override
  String get clearPropsTip => 'Clear graphics. Removes graphics from the screens. Ctrl+Z restores them.';

  @override
  String get clearAudioTip => 'Clear audio. Stops the audio that plays. Ctrl+Z plays the track again from the start.';

  @override
  String get clearMsgTip => 'Clear Stage message. Takes the message off the Stage screen. Ctrl+Z restores it.';

  @override
  String get clearSlideTip =>
      'Clear slide. Takes the slide off the screens. The background and the music stay. Next shows the same slide again.';

  @override
  String monitorOpenWindowTip(String name) {
    return 'Open $name in a window. Shows a live view of $name in its own window. The screens do not change.';
  }

  @override
  String get openDetailsTip => 'View details. Opens the details of this screen. The screens do not change.';

  @override
  String get liveStageTimerTip => 'Stage timer. Opens the Stage timer panel. Nothing starts until you start the timer.';

  @override
  String liveScreenShowTip(String screen) {
    return 'Show current picture on $screen. Shows the live picture again on $screen. Hide picture on $screen takes it off again.';
  }

  @override
  String liveScreenHideTip(String screen) {
    return 'Hide picture on $screen. Hides the picture on $screen. Show current picture on $screen shows it again.';
  }

  @override
  String get settingsTip => 'Settings. Opens the settings. The screens do not change.';

  @override
  String get deckStopTip => 'Disable slide remote. Stops the clicker from moving the slides. The slide on air stays.';

  @override
  String get deckEnableTip =>
      'Enable slide remote. Page Up and Page Down on your clicker then move the slides. It works until you leave this card.';

  @override
  String get phoneShowTip =>
      'Show QR code and link. Shows the code that connects a phone or tablet as a remote. The screens do not change.';

  @override
  String get phoneLocalOnlyTip =>
      'Use local network. Makes a new code that works only on this network. The screens do not change.';

  @override
  String get phoneStopTip => 'Disconnect phone. Stops the phone from moving the slides. You can pair it again.';

  @override
  String get phoneHideTip => 'Hide QR code. Hides the code in this panel. The link stays valid.';

  @override
  String get phoneCancelTip => 'Cancel. Closes the code and stops the pairing. The link no longer works.';

  @override
  String get phonePairTip =>
      'Pair phone or tablet. Shows a code that connects a phone or tablet as a remote. The screens do not change.';

  @override
  String get phoneHideDialogTip => 'Hide QR code. Closes this window. The screens do not change.';

  @override
  String get phoneCopyTip => 'Copy link. Puts the link on the clipboard. Nothing else changes.';

  @override
  String get phoneCopiedTip => 'Link copied. The link is on the clipboard. Select it again to copy it once more.';

  @override
  String get graphicCloseTip => 'Close. Closes the graphic editor without saving. The screens do not change.';

  @override
  String get graphicWrapTip =>
      'Split into two lines. Moves the words after the middle space into the second field. Nothing is saved until you select Save draft.';

  @override
  String get graphicDurationUndoTip =>
      'Return to duration options. Closes the custom time and shows the duration options again. The number you typed is not used.';

  @override
  String get graphicKeepTip => 'Save draft. Saves the graphic in Live tools. The screens do not change.';

  @override
  String graphicOnTip(String name) {
    return 'Show on $name. Shows this graphic on $name now. Select Hide this graphic to remove it.';
  }

  @override
  String get graphicPrepareTip => 'Prepare sermon point. Opens the graphic editor. The screens do not change.';

  @override
  String get laptopStageOnTip =>
      'Show the code on Stage. Replaces the Stage message with the laptop page and code. The other screens do not change.';

  @override
  String get laptopStageOffTip =>
      'Remove the code from Stage. Takes the code off the Stage screen. The other screens do not change.';

  @override
  String get laptopDisconnectBtnTip =>
      'Disconnect laptop. Ends the connection with the speaker laptop. The speaker can connect again with the same code.';

  @override
  String get boothAccessTip =>
      'Booth access. Opens the booth access settings, where the laptop code comes from. The screens do not change.';

  @override
  String get liveMediaAddEndTip =>
      'Add at end. Adds the file as a card at the end of the rundown. The screens do not change.';

  @override
  String liveMediaAddAfterTip(String name) {
    return 'Add after $name. Adds the file as a card after $name in the rundown. The screens do not change.';
  }

  @override
  String get liveMediaChooseTip =>
      'Choose file… Opens a window to pick a picture or video. Nothing is added until you add it.';

  @override
  String get liveMediaPasteTip =>
      'Paste file path. Takes the file path from the clipboard and prepares that file. Nothing is added until you add it.';

  @override
  String get clipRetryTip => 'Retry preview. Loads the preview again. The screens do not change.';

  @override
  String get copyContentTip => 'Copy text. Puts the text on the clipboard. Nothing else changes.';

  @override
  String get previewCardTip => 'Preview. Shows this card in the slide list. The screens do not change.';

  @override
  String get liveBackgroundTip =>
      'Background. Opens all backgrounds beside the slides of this card. Press again to close. The screens do not change.';

  @override
  String get liveApplySavedTip =>
      'Apply to Live. Shows this slide again with the saved changes. To undo this, select the previous background or appearance again.';

  @override
  String get versesTitle => 'Verses';

  @override
  String get versesTip =>
      'Verses. Opens Bible verses beside the slides of this presentation. Press again to close. The screens do not change.';

  @override
  String get verseFind => 'Find a verse';

  @override
  String get verseFindHint => 'Find a verse, for example john 3 16';

  @override
  String get versesInFile => 'Written in this file';

  @override
  String get versesInRundown => 'Already in this segment';

  @override
  String get versesEmpty => 'This file does not name a verse. Type a verse or some of its words above.';

  @override
  String get versePrepare => 'Prepare this verse';

  @override
  String get versePrepareTip =>
      'Prepare this verse. The verse goes on the screens when you press Space. The screens do not change now.';

  @override
  String get verseRowTip =>
      'Click to show this verse. Right-click to prepare it. After this verse, Space shows the slide of the presentation again.';

  @override
  String get returnHere => 'Return here';

  @override
  String get liveCardAppearanceTip =>
      'Card appearance. Opens the appearance settings of this card. The screens do not change.';

  @override
  String get inspectorItemTip => 'Card details. Opens the details of this card. The screens do not change.';

  @override
  String get orderForServiceTip =>
      'Song order. Shows the verses, choruses and repeats on this card. The screens do not change.';

  @override
  String get cueForNextTip =>
      'Cue this slide. Space shows this slide next. Select Cancel cue to restore the previous order.';

  @override
  String get cancelCueTip =>
      'Cancel cue. Removes the cue, so Next follows the rundown order again. The screens do not change.';

  @override
  String get editLyricsAtSlideTip => 'Edit lyrics. Opens the song editor at this slide. The screens do not change.';

  @override
  String get insertSlideAfterTip =>
      'Insert slide after this one. Opens the song editor to write a new slide after this one. The screens do not change.';

  @override
  String get liveAddSongTip =>
      'Add song. Opens a list to pick a song for this segment. Nothing is added until you pick one.';

  @override
  String get liveAddTextTip =>
      'Add text. Opens a panel to add a text card to this segment. Nothing is added until you confirm it.';

  @override
  String get libraryAddContentTip =>
      'Add content. Opens a panel to pick content from the library for this segment. Nothing is added until you pick one.';

  @override
  String get collapseSegmentTip =>
      'Hide segment cards. Folds the cards of this segment in the list. Nothing is removed.';

  @override
  String get expandSegmentTip =>
      'Show segment cards. Unfolds the cards of this segment in the list. The screens do not change.';

  @override
  String get runOmitTip => 'Skip this segment. Skips every card of this segment in this service. You can restore it.';

  @override
  String get runOmitCardTip => 'Skip this card. Skips this card in this service. You can restore it.';

  @override
  String get runOmitVideoTip => 'Skip this video. Skips this video in this service. You can restore it.';

  @override
  String get runRestoreTip =>
      'Restore segment. Makes the skipped cards playable again in this service. The rundown does not change.';

  @override
  String get runRestoreCardTip =>
      'Restore card. Makes this card playable again in this service. The rundown does not change.';

  @override
  String get backToLiveTip => 'Back to Live. Leaves practice and returns to Live. The real screens stay as they are.';

  @override
  String get practiceAgainTip =>
      'Restart this exercise. Starts this exercise again from the beginning. The real screens do not change.';

  @override
  String get practiceNextTip => 'Next exercise. Opens the next exercise. The real screens do not change.';

  @override
  String get practiceCloseTip => 'Close practice. Leaves practice and returns to Live. The real screens do not change.';

  @override
  String get frReturnSetupTip =>
      'Back to setup. Leaves practice and returns to the setup steps. The real screens do not change.';

  @override
  String get practiceSearchTip => 'Search. Opens the search for songs and readings. The real screens do not change.';

  @override
  String get practiceApplyTip => 'Apply. Marks this step as done. This is practice, so no real layout changes.';

  @override
  String get recoveryOfferTip =>
      'Resume session. Opens a review of where the last session stopped. The screens do not change.';

  @override
  String get recoveryDismissTip => 'Dismiss. Hides the offer to resume the last session. The screens do not change.';

  @override
  String recoveryHideTip(String name) {
    return '$name. Hides the content on this screen, as it was in the last session. You can show it again.';
  }

  @override
  String get recoveryCloseTip => 'Close. Closes this review. The offer to resume stays.';

  @override
  String get recoveryEditTip => 'Edit rundown. Opens the rundown in Edit at the last card. The screens do not change.';

  @override
  String get recoveryPrepTip =>
      'Cue this slide. Makes the last slide the next one. The screens do not change until you press Space.';

  @override
  String get scriptureFormatTip =>
      'Verse format. Opens the choices for verse numbers and the translation name. The screens do not change.';

  @override
  String get backToEditSearchTip => 'Back to rundown. Closes the search. The rundown does not change.';

  @override
  String get bibleSearchTip =>
      'Find Scripture. Shows only Bible verses and passages in the results. Select it again to show everything.';

  @override
  String paletteGoTip(String name) {
    return '$name. Opens it in Edit. The screens do not change.';
  }

  @override
  String get biblesReloadTip => 'Reload Bibles. Loads the list of Bibles again. Nothing else changes.';

  @override
  String get bibleSeeResultsTip => 'Back to results. Closes the preview and shows the results again. Nothing is added.';

  @override
  String get biblePreviewTip =>
      'Preview slides. Shows the slides that this verse makes. Nothing is added and the screens do not change.';

  @override
  String get bibleResultsTip => 'Results. Returns to the search results. Nothing is added.';

  @override
  String get bibleSplitAutoTip =>
      'Fit to screens. Lets the app choose how many slides the verse needs. The preview updates.';

  @override
  String bibleSplitPartsTip(int parts) {
    return '$parts. Splits the verse into $parts slides. The preview updates.';
  }

  @override
  String get addScriptureTip =>
      'Add and cue. Adds the verse to the open rundown and cues it as next. The screens do not change until you press Space.';

  @override
  String editAddToSegmentTip(String segment) {
    return 'Add to $segment. Adds the verse to $segment in the rundown. The screens do not change.';
  }

  @override
  String get paletteViewCardTip => 'View card. Shows the slides of this card. The next cue does not change.';

  @override
  String openCardInEditTip(String title) {
    return 'Open in Edit · $title. Opens this card in Edit. The screens do not change.';
  }

  @override
  String get searchIconTip => 'Search. Finds content, menus and actions. The screens do not change.';

  @override
  String get searchAllTip => 'Search all. Finds content, menus and actions everywhere. The screens do not change.';

  @override
  String get backToEditSongTip => 'Back to rundown. Closes the song editor. Your edits are saved.';

  @override
  String get endLiveBtnTip =>
      'End Live. Clears the screens and stops audio and the Stage timer. It asks first, and rundown progress stays saved.';

  @override
  String get startOverBtnTip =>
      'Start again. Resets timers and progress, restores skipped cards and clears the Stage message. The slide on air stays.';

  @override
  String rundownOpenTip(String name) {
    return '$name. Opens this rundown in Live. The screens do not change.';
  }

  @override
  String get runReturnTip => 'Back to service timing. Returns to the overview of the service timing. Nothing changes.';

  @override
  String get runPrepareTip =>
      'Cue for Space. Cues this card and closes the timing panel. The screens do not change until you press Space.';

  @override
  String runTakeTip(String name) {
    return 'Show $name now. Replaces what is on air with $name at once. To return, select the earlier card.';
  }

  @override
  String get runApplyTip =>
      'Set time left. Sets the time left for this card to the minutes you typed. Only the estimate changes. Playback and timers stay the same.';

  @override
  String get runScheduleTip =>
      'Plan card durations. Opens the rundown so you can set a duration for each card. The screens do not change.';

  @override
  String get runExtendTip =>
      'Add 15 min. Adds 15 minutes to the estimate for this card. Playback and timers stay the same.';

  @override
  String get runUpdateTip =>
      'Update estimate. Opens a field to type the minutes left for this card. Nothing changes until you select Set time left.';

  @override
  String get runClearTip => 'Remove estimate. Removes your estimate for this card. Playback and timers stay the same.';

  @override
  String get runResetTip =>
      'Use planned duration. Uses the duration from the rundown for this card again. Playback and timers stay the same.';

  @override
  String get runGoCardTip =>
      'Skip playing video… Opens a check of the next card. Nothing changes on the screens until you show the card.';

  @override
  String get runGoNextTip =>
      'End this segment… Opens a check of the first card after this segment. Nothing changes on the screens until you show the card.';

  @override
  String get copySlideTextTip =>
      'Copy slide text. Puts the text of the slide or the selected slides on the clipboard. The slides do not change.';

  @override
  String get deselectSlideTip => 'Deselect slide. Removes this slide from your selection. The slide does not change.';

  @override
  String get selectSlideTip => 'Select slide. Adds this slide to your selection. The slide does not change.';

  @override
  String get selectAllSlidesTip => 'Select all slides. Selects every slide in this list. The slides do not change.';

  @override
  String get cardSelectNoneTip => 'Deselect all. Clears your selection. The slides do not change.';

  @override
  String get rdOpenCardTip => 'Open card. Opens the card that still needs content in Edit. The screens do not change.';

  @override
  String get rdOpenCardViewTip => 'Open card. Shows this card in the slide list. The screens do not change.';

  @override
  String get rdOpenLiveTip => 'Open in Live. Opens this rundown in Live. The screens do not change.';

  @override
  String get rdInEditTip => 'Edit rundown. Opens this rundown in Edit to add cards. The screens do not change.';

  @override
  String get tileSizeTip =>
      'Slide preview size. Select the size of the slides in the center panel. The screens do not change.';

  @override
  String get tileFitTip =>
      'Fit to panel. Shows all slides in the center panel with the largest possible text. The screens do not change.';

  @override
  String get tileSmallTip => 'Small previews. Shows small slides in the center panel. The screens do not change.';

  @override
  String get tileMediumTip => 'Medium previews. Shows medium slides in the center panel. The screens do not change.';

  @override
  String get tileLargeTip => 'Large previews. Shows large slides in the center panel. The screens do not change.';

  @override
  String get livePrepareNextTip =>
      'Cue this card. Space shows this card next. Select Cancel cue to restore the previous order.';

  @override
  String livePrepareSlideTip(int n) {
    return 'Cue from slide $n. Space starts the song at slide $n. Select Cancel cue to restore the previous order.';
  }

  @override
  String get clipNewFileLiveTip =>
      'Show new file live. Replaces the file now playing on the screens with the saved file. The file now playing stops.';

  @override
  String get clipPlaySavedTip =>
      'Show new version live. Plays the file with its saved start, end and volume. The version now playing stops.';

  @override
  String get liveStartTip => 'Start. Shows the indicated cue on the screens. Clear all takes it off.';

  @override
  String get liveAdvanceTip => 'Next. Shows the next slide on the screens. To return, select an earlier slide.';

  @override
  String get liveRestoreTip =>
      'Show again. Shows the same slide on the screens again and does not go to the next one. Clear all takes it off.';

  @override
  String liveEditNextTip(String key) {
    return 'Advance Live ($key). Shows the next slide on the screens while you stay in Edit. Clear all takes it off.';
  }

  @override
  String get segControlTip =>
      'Segment controls. Opens the choices for the countdown, music, logo and background of this segment. The screens do not change until you choose one.';

  @override
  String get segPauseTimerTip =>
      'Pause countdown. Holds the countdown on the screens at its time. Resume countdown runs it again.';

  @override
  String get segResumeTimerTip =>
      'Resume countdown. Runs the countdown again from where it stopped. Pause countdown holds it again.';

  @override
  String get segClockRecheckTip =>
      'Use the booth clock again. Sets the countdown again from the booth computer clock. The screens show the new time.';

  @override
  String get segRestartTimerTip =>
      'Restart countdown. Sets the countdown back to its full time on the screens. The time that was left is not kept.';

  @override
  String get segShowTimerTip =>
      'Show countdown. Shows the hidden countdown on the screens again. Hide countdown hides it.';

  @override
  String get segHideTimerTip => 'Hide countdown. Takes the countdown off the screens. Show countdown shows it again.';

  @override
  String get segEndTimerTip =>
      'Stop countdown. Stops the countdown and takes it off the screens. Restart countdown starts it again.';

  @override
  String get segStopMusicTip => 'Stop music. Stops the music of this segment. Play music starts it again.';

  @override
  String get segPlayMusicTip => 'Play music. Plays the music saved for this segment. Stop music stops it.';

  @override
  String get segPreviousTrackTip => 'Previous track. Plays the track before this one. Next track plays the one after.';

  @override
  String get segNextTrackTip =>
      'Next track. Plays the next track of the segment music. Previous track plays the earlier track again.';

  @override
  String get segHideLogoTip => 'Hide logo. Takes the logo off the screens. Show logo shows it again.';

  @override
  String get segShowLogoTip => 'Show logo. Puts the segment logo on the screens. Hide logo takes it off.';

  @override
  String get segHideBackgroundTip =>
      'Hide segment background. Takes the segment background off the screens. Show segment background shows it again.';

  @override
  String get segShowBackgroundTip =>
      'Show segment background. Puts the segment background on the screens. Hide segment background takes it off.';

  @override
  String get stageTimerStartTip => 'Start timer. Starts a countdown on the Stage screen. End timer stops it.';

  @override
  String get stageTimerPauseTip => 'Pause. Holds the Stage timer at its time. Resume runs it again.';

  @override
  String get stageTimerResumeTip => 'Resume. Runs the Stage timer again from where it stopped. Pause holds it again.';

  @override
  String get stageTimerEndTip =>
      'End timer. Stops the Stage timer and takes it off the Stage screen. Ctrl+Z restores it.';

  @override
  String get liveToolsTip => 'Live tools. Opens the list of Live tools. The screens do not change.';

  @override
  String get liveMediaToolTip =>
      'Prepare media. Opens the panel to add a picture or video to the rundown. The screens do not change.';

  @override
  String get propsToolTip =>
      'Speaker name or sermon point. Opens a preview of the graphic. Select Show to display it on the selected screen.';

  @override
  String get liveAudioTip => 'Audio. Opens the panel to play music. Nothing plays until you choose to play.';

  @override
  String liveAudioNowTip(String name) {
    return 'Audio · $name. Opens the audio panel. The sound does not change.';
  }

  @override
  String get moreMessagesTip =>
      'More messages. Opens more ready-made Stage messages. The Stage message does not change until you select one.';

  @override
  String stageChipTip(String message) {
    return '$message. Shows this message on the Stage screen in place of the current one. Clear Stage message takes it off.';
  }

  @override
  String get liveToolCloseTip => 'Close. Closes this tool panel. What is on the screens stays.';

  @override
  String presetApplyTip(String name) {
    return 'Apply $name until the next card. Gives every screen this display preset now. Ctrl+Z restores the previous display preset.';
  }

  @override
  String presetPreviewTip(String name) {
    return 'Preview $name. Shows this display preset in the preview. The screens do not change.';
  }

  @override
  String get previewLookTip => 'Preview. Shows this display preset in the preview. The screens do not change.';

  @override
  String get stageLayoutMenuTip =>
      'Change Stage layout. Opens the Stage layouts for this output. The screens do not change until you choose one.';

  @override
  String get stageFollowsBtnTip =>
      'Follow preset. Gives this Stage output the layout of the preset now. Choose a layout to change it again.';

  @override
  String stageLayoutPickTip(String name) {
    return '$name. Puts this layout on this Stage output now. Follow preset returns to the preset layout.';
  }

  @override
  String get presetAutoBtnTip =>
      'Follow card. The screens use the display preset of the live card. Ctrl+Z restores the display preset that you chose.';

  @override
  String get messageShowTip =>
      'Show. Puts the typed message on the Stage screen in place of the current one. Hide takes it off.';

  @override
  String get messageHideTip => 'Hide. Takes the message off the Stage screen. You can show it again.';

  @override
  String timerStartTip(String name) {
    return 'Start. Starts the $name timer on the Stage screen. Pause holds it.';
  }

  @override
  String timerPauseTip(String name) {
    return 'Pause. Holds the $name timer at its time. Start runs it again.';
  }

  @override
  String timerResetTip(String name) {
    return 'Reset $name. Sets this timer back to its start. Ctrl+Z restores the time.';
  }

  @override
  String get timeLeftApplyTip =>
      'Apply. Sets the time left on the timer to the time you typed. Ctrl+Z restores the old time.';

  @override
  String get nextTrackTip => 'Next track. Plays the next track now. The track playing now stops.';

  @override
  String get audioStopTip => 'Stop. Stops the audio. Ctrl+Z plays the track again from the start.';

  @override
  String get chooseMusicTip =>
      'Select playlist. Lists the available playlists. Music starts only when you select Play.';

  @override
  String musicPickTip(String name) {
    return '$name. Chooses these audio tracks. Nothing plays until you press Play.';
  }

  @override
  String get audioPlayTip => 'Play. Plays the first track of the chosen audio tracks now. Stop ends it.';

  @override
  String get webAccessConnectTip =>
      'Connect. Signs in to the booth with this access ID and passcode. The screens do not change.';

  @override
  String get webAccessConnectingTip => 'Connecting… Waiting for the booth to answer. The screens do not change.';

  @override
  String get editStageMessageTip =>
      'Edit message before sending. Puts this message in the text box so you can change it. The Stage message does not change until you select Show.';

  @override
  String get outputLayoutTip => 'Layout. Opens the layout editor for this card. Nothing changes until you save.';

  @override
  String get layoutEditCardTip => 'Edit layout. Opens the layout editor for this card. Nothing changes until you save.';

  @override
  String get outputLayoutMenuTip =>
      'Layout. Opens a menu to edit the layout of this card. Nothing changes until you save.';

  @override
  String get inspectorAppearanceTip =>
      'Edit layout. Opens a menu to edit the layout of this card or the preset it uses. Nothing changes until you save.';

  @override
  String get layoutOpenTip =>
      'Edit this card’s layout. Opens the layout editor for this card only. Nothing changes until you save.';

  @override
  String layoutEditPresetTip(String name) {
    return 'Edit preset “$name”. Opens the preset editor. Saving it changes every card that uses this preset.';
  }

  @override
  String get retrySaveTip => 'Retry save. Sends your unsaved changes to the booth again. Nothing else changes.';

  @override
  String get useBoothVersionTip =>
      'Use booth version… Asks first. Then it replaces your changes with the booth version.';

  @override
  String get useMyVersionTip =>
      'Use my version… Asks first, then replaces the booth version with yours. A live presentation changes on the screens at once.';

  @override
  String get createSongTip => 'Create song. Opens a form for a new song. Nothing is saved until you save the song.';

  @override
  String get cancelDraftTip =>
      'Cancel. Discards your draft and shows the saved lyrics again. The screens do not change.';

  @override
  String get liveLyricsApplyTip =>
      'Apply to Live. Saves the changes and updates the screens now. To change it back, edit the words again.';

  @override
  String get liveLyricsSaveTip => 'Save changes. Saves the changes to the song. The screens do not change.';

  @override
  String get keepChangeTip => 'Keep my change. Saves your edit as you typed it. The song keeps the new words.';

  @override
  String get putBackTip =>
      'Restore original words. Restores the old words in the lyrics. Your edit to those words is lost.';

  @override
  String get acceptSuggestionTip =>
      'Accept. Replaces the underlined word with the suggestion. Undo correction restores the old word.';

  @override
  String get keepTypedTip =>
      'Keep as typed. Keeps your spelling and stops the suggestion for this word. The lyrics do not change.';

  @override
  String get undoSpellingTip =>
      'Undo correction. Restores the word that was there before. This word is not corrected again.';

  @override
  String jumpSlideTip(int n) {
    return 'slide $n. Shows slide $n in the editor. The words do not change.';
  }

  @override
  String get checkSlideBreaksTip =>
      'Check slide breaks. Checks where the lyrics split into slides. It shows proposals first, and you choose which to accept.';

  @override
  String get addTranslationTip =>
      'Add translation. Opens the languages panel for this song. The screens do not change.';

  @override
  String get lyricReviewCloseTip => 'Close review. Hides this result. The lyrics do not change.';

  @override
  String get closeLyricsTip => 'Close. Closes the editor. It saves your words, or asks before it discards them.';

  @override
  String get useBoothLyricsTip =>
      'Use booth version… Loads the booth version of these lyrics. Asks first when you have unsaved words.';

  @override
  String get insertSlideTip =>
      'Insert slide. Adds a new slide with these words after the current slide. The screens do not change.';

  @override
  String get addRundownTip =>
      'Add rundown. Opens a form to start an empty rundown or use a template. Nothing is created until you select Create rundown.';

  @override
  String get addTemplateTip =>
      'Add template. Opens a form for a new template. Nothing is created until you select Create template.';

  @override
  String get templateDetailsTip =>
      'Template details. Opens the name and card durations of this template. Nothing changes until you save.';

  @override
  String get serviceDetailsTip =>
      'Service details. Opens the name, date and times of this rundown. Nothing changes until you save.';

  @override
  String get skipDurationTip =>
      'Discard this duration. Drops your duration for a card that was removed or locked. The saved rundown does not change.';

  @override
  String get dayBackTip => 'Previous day. Moves the date back by one day. Nothing is saved until you save the form.';

  @override
  String get dayNextTip => 'Next day. Moves the date forward by one day. Nothing is saved until you save the form.';

  @override
  String get saveDurationsTip =>
      'Save durations. Saves the planned time of each card. You can change the times again later.';

  @override
  String get saveDetailsTip =>
      'Save changes. Saves the details of this rundown or template. You can change them again later.';

  @override
  String get createTemplateTip => 'Create template. Saves a new template. No rundown changes.';

  @override
  String get createRundownTip => 'Create rundown. Saves a new rundown. The screens do not change.';

  @override
  String stageTimerTip(String name) {
    return 'Stage timer. Opens the Stage timer settings of “$name”. Nothing changes until you save.';
  }

  @override
  String get removeTimerTip =>
      'Remove timer. Removes the Stage timer from this segment. A timer that already runs does not change.';

  @override
  String get saveTimerTip =>
      'Save timer. Saves the Stage timer for this segment. A timer that already runs does not change.';

  @override
  String get fixTitleTip => 'Edit title. Moves the cursor to this title in the pasted list. Nothing is added.';

  @override
  String get createSongFromTitleTip =>
      'Create song. Opens a form for a new song with this title. When you save it, the song goes into the Library.';

  @override
  String get chooseVersionTip =>
      'Choose a version. Shows the versions of this song in the Library. The version you select goes into the segment.';

  @override
  String setlistAddTip(int count, String segment) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count songs', one: 'one song');
    return 'Add $_temp0 to $segment. Adds the matched songs to the segment. Titles without a match stay in the list.';
  }

  @override
  String addToSegmentWaitTip(String segment) {
    return 'Add to $segment. Adds the matched songs to the segment. It works when at least one song matches.';
  }

  @override
  String get openInLiveTip =>
      'Open in Live. Opens this rundown in Live. No slide is sent, so the screens do not change.';

  @override
  String get keepRundownTip => 'Keep rundown. Removes the request to delete it. The rundown stays as it is.';

  @override
  String get deleteRundownTip => 'Delete rundown. Deletes this rundown after you confirm. You cannot undo this.';

  @override
  String segmentMediaTip(String name) {
    return 'Music, background & countdown. Opens the settings of “$name”, with its logo and slide timing. Nothing changes until you save.';
  }

  @override
  String addToSegmentOpenTip(String segment) {
    return 'Add to $segment. Opens the Library for this segment. Nothing is added until you choose an item.';
  }

  @override
  String layoutBackTip(String name) {
    return '$name. Returns to the previous screen. Asks first if you have unsaved layout changes.';
  }

  @override
  String get undoDisplayTip =>
      'Undo display change. Reverses your last change in this layout. Nothing is saved until you select Save to card.';

  @override
  String get layoutRedoTip =>
      'Redo. Makes the change that you reversed again. Nothing is saved until you select Save to card.';

  @override
  String get layoutSaveTip =>
      'Save to card. Saves this layout to this card only. A slide on air changes when you select it again.';

  @override
  String get layoutKeepTip => 'Keep editing. Closes this question and returns to the layout editor. Nothing changes.';

  @override
  String get layoutDiscardTip =>
      'Discard changes. Closes the layout editor without saving. Your layout changes are lost.';

  @override
  String get audienceEditTip =>
      'Audience. Switches this editor to the Audience layout. Your changes stay in the draft.';

  @override
  String get stageEditTip => 'Stage. Switches this editor to the Stage layout. Your changes stay in the draft.';

  @override
  String get applyLayoutTip =>
      'Apply. Saves the layout to this card and closes the editor. A slide on air changes when you select it again.';

  @override
  String get addContentTip =>
      'Add content. Opens the Library to choose what to add to this segment. Nothing is added until you choose.';

  @override
  String get reloadPresetsTip =>
      'Reload display presets. Loads the list of display presets from the booth again. Nothing changes.';

  @override
  String get selectAllCardsTip =>
      'Select all. Selects every card that you can change. Nothing changes until you choose an action.';

  @override
  String get deselectAllCardsTip => 'Deselect all. Clears the selection. The cards do not change.';

  @override
  String copyLayoutTip(String title) {
    return 'Copy layout from $title. Asks first, then replaces the layout of the other selected cards. Ctrl+Z restores the old layouts.';
  }

  @override
  String get pickSongTip =>
      'Select a song. Opens the song list for this placeholder card. The card does not change until you choose a song.';

  @override
  String get verseLayoutTip => 'Verse layout. Opens the layout editor for this verse. Nothing changes until you save.';

  @override
  String get replaceFileTip =>
      'Replace file. Opens the media Library. The file that you choose replaces the file of this card, and you cannot undo this.';

  @override
  String get editLyricsTip =>
      'Edit lyrics. Opens the lyrics of this song for editing. Changes to a live slide stay off the screens until you select Apply to Live.';

  @override
  String get editLiturgyTip =>
      'Edit liturgy. Opens this liturgy for editing. If it is on air, the screens update as you type.';

  @override
  String get editSlidesTip =>
      'Edit slides. Opens the slides of this card for editing. If a slide is on air, the screens update as you type.';

  @override
  String get chooseBackgroundTip =>
      'Choose a background for this card. Opens the media Library to pick a background. The card changes only when you choose one.';

  @override
  String get restoreBackgroundTip =>
      'Restore default background. Removes the background that you chose for this card. To use that background again, choose it.';

  @override
  String get editPowerPointTip =>
      'Edit PowerPoint. Opens the slides of this file in the editor. Nothing changes until you save.';

  @override
  String get reviewFileTip => 'Review file. Opens the slides of this file for review. Nothing changes until you save.';

  @override
  String get prepareGraphicTip =>
      'Prepare sermon point. Opens a draft graphic for this card. The screens do not change.';

  @override
  String get editInTemplateTip =>
      'Edit in template. Opens the template that this rundown came from. Nothing changes until you save.';

  @override
  String get openReferenceTip => 'Open reference. Selects the card that this card refers to. Nothing changes.';

  @override
  String get arrangeVideosTip =>
      'Arrange slides & videos. Opens a panel to order the slides and videos of this deck. Each move is saved at once, and Undo reverses it.';

  @override
  String get arrangeSlidesTip =>
      'Arrange slides. Opens a panel to change the order of the slides. Each move is saved at once, and Undo reverses it.';

  @override
  String get createLiturgyTip => 'Create liturgy. Opens a form for a new liturgy. Nothing is saved until you save it.';

  @override
  String get importDeckTip => 'Import PDF or PowerPoint… Opens a file picker. The original file does not change.';

  @override
  String get pasteSongListTip =>
      'Paste song list. Opens a pane to paste titles and match them to Library songs. Nothing is added until you add the songs.';

  @override
  String get driveDeckTip =>
      'Import from Google Drive. Opens Google Drive to pick a presentation file. The original file does not change.';

  @override
  String get imageSlidesTip =>
      'Slides from images. Opens a panel to pick pictures and make a new presentation. Nothing is created until you confirm.';

  @override
  String get canvaImportTip =>
      'Import from Canva. Opens Canva to pick a design to import as a presentation. Your Canva design does not change.';

  @override
  String get canvaRunTip => 'Canva. Opens the Canva import to show its progress or result. Nothing changes.';

  @override
  String get laptopCardTip =>
      'Speaker\'s laptop. Adds a card to this segment that shows the speaker\'s laptop screen. The screens do not change.';

  @override
  String get uploadMediaCardTip =>
      'Import file… Uploads a picture or video from this browser as a new Media card in this segment. The original stays on your computer.';

  @override
  String get uploadBackgroundTip =>
      'Import background. Uploads a picture or video from this browser to the media library. No card changes.';

  @override
  String get importFileTip =>
      'Import file… Opens a file picker and copies the files into the media library. The originals stay where they are.';

  @override
  String get importBackgroundTip =>
      'Import background. Opens a file picker and copies the files into the media library. The originals stay where they are.';

  @override
  String get canvaMediaTip =>
      'Media from Canva. Opens Canva to pick pictures or videos. They are copied into the media library.';

  @override
  String get driveMediaTip =>
      'Import from Google Drive. Opens Google Drive to pick pictures or videos. They are copied into the media library.';

  @override
  String get tabAllTip => 'All. Shows every kind of content in the list. Nothing changes.';

  @override
  String get tabSongsTip => 'Songs. Shows only songs in the list. Nothing changes.';

  @override
  String get tabLiturgyTip => 'Liturgy. Shows only liturgies in the list. Nothing changes.';

  @override
  String get tabScriptureTip => 'Scripture. Shows only Bible readings in the list. Nothing changes.';

  @override
  String get tabTextTip => 'Text. Shows only text cards in the list. Nothing changes.';

  @override
  String get tabPresentationsTip => 'Presentations. Shows only presentations in the list. Nothing changes.';

  @override
  String get tabMediaTip => 'Images and videos. Shows only pictures and videos in the list. Nothing changes.';

  @override
  String get tabBackgroundsTip =>
      'Backgrounds. Shows only backgrounds: the built-in ones and your own files. The screens do not change.';

  @override
  String get tabPostersTip => 'Posters & videos. Shows only posters and videos in the list. Nothing changes.';

  @override
  String get addMediaTip =>
      'Add media… Opens a file picker and copies the files into the media library. The originals stay where they are.';

  @override
  String get retryPreviewTip =>
      'Retry preview. Tries to load the preview of this file again. The file does not change.';

  @override
  String get showMatchesTip => 'Show matches. Shows the results from every collection. Nothing changes.';

  @override
  String get showBackgroundsTip => 'Backgrounds. Switches the list to backgrounds. Nothing changes.';

  @override
  String get showPostersTip => 'Posters & videos. Switches the list to posters and videos. Nothing changes.';

  @override
  String get reloadMediaTip =>
      'Reload media library. Reads the list of pictures and videos again. Your files stay as they are.';

  @override
  String get loadingPreviewTip => 'Loading preview… Gets the preview of this file. Nothing changes.';

  @override
  String get saveCollectionTip =>
      'Save collection. Puts this file in the collection that you named. The file itself does not change.';

  @override
  String get addSegmentTip =>
      'Add segment. Opens a field for the name of a new segment. Nothing is added until you select Add.';

  @override
  String get addSegmentNowTip => 'Add. Adds a segment with this name at the end. Ctrl+Z removes it again.';

  @override
  String segmentMenuTip(String name) {
    return 'Actions for $name. Opens a menu to change the name, music, background, Stage timer or position of this segment, or to remove it. Nothing changes until you choose an action.';
  }

  @override
  String emptySegmentTip(String name) {
    return 'Actions for $name. Opens the menu for this empty segment. The screens do not change.';
  }

  @override
  String get renameSegmentTip => 'Rename. Lets you type a new name for this segment. Ctrl+Z restores the old name.';

  @override
  String get stageTimerMenuTip =>
      'Set Stage timer. Opens the Stage timer settings of this segment. Nothing changes until you save.';

  @override
  String get segmentUpTip => 'Move up. Moves this segment one place up in the rundown. Ctrl+Z moves it back.';

  @override
  String get segmentDownTip => 'Move down. Moves this segment one place down in the rundown. Ctrl+Z moves it back.';

  @override
  String get clipMotionTip => 'Play preview. Plays the clip here with no sound. The screens do not change.';

  @override
  String get clipEnlargeTip => 'Enlarge preview. Shows a bigger picture here. The screens do not change.';

  @override
  String get deckBackListTip => 'Back to presentations. Shows the list of presentations again. Nothing changes.';

  @override
  String get deckViewerCloseTip =>
      'Back to slides. Closes this view and returns to the slide list. The screens do not change.';

  @override
  String get deckEditTextTip =>
      'Edit text. Shows the text of this box so you can correct it. Nothing changes until you type.';

  @override
  String get deckAddTextTip => 'Text box. Adds a text box to this slide and saves it in the PPTX. Undo removes it.';

  @override
  String get deckAddRectTip =>
      'Add rectangle. Adds a rectangle to this slide and saves it in the PPTX. Undo removes it.';

  @override
  String get deckRestoreObjectTip =>
      'Restore position and size. Moves this object to its position and size in the file. Undo reverses this.';

  @override
  String get previewRetryTip => 'Retry preview. Loads the preview again. Nothing else changes.';

  @override
  String imageRowTip(String name) {
    return '$name. Selects or deselects this image. Images are added after you select Choose images.';
  }

  @override
  String get imagePickTip =>
      'Choose images. Adds the pictures you pick to this new presentation. Nothing is saved until you select Create presentation.';

  @override
  String get imageDriveTip =>
      'Import from Google Drive. Adds a picture from Google Drive to this new presentation. Nothing is saved until you select Create presentation.';

  @override
  String slideEarlierNewTip(String name) {
    return 'Move up · $name. Moves this slide one place up. Nothing is saved until you select Create presentation.';
  }

  @override
  String slideEarlierSavedTip(String name) {
    return 'Move up · $name. Moves this slide one place up for all cards that use this presentation. Undo moves it back.';
  }

  @override
  String slideLaterNewTip(String name) {
    return 'Move down · $name. Moves this slide one place down. Nothing is saved until you select Create presentation.';
  }

  @override
  String slideLaterSavedTip(String name) {
    return 'Move down · $name. Moves this slide one place down for all cards that use this presentation. Undo moves it back.';
  }

  @override
  String imageRemoveTip(String name) {
    return 'Remove $name. Takes this picture out of the new presentation. The picture file is not deleted.';
  }

  @override
  String get imageDeckCancelTip => 'Cancel. Closes this window without creating the presentation. Nothing is saved.';

  @override
  String get imageDeckSaveTip =>
      'Create presentation. Saves these images as a new presentation in the library. The screens do not change.';

  @override
  String deckPageTip(String n) {
    return 'Page $n. Shows page $n of the file. The screens do not change.';
  }

  @override
  String get deckRestoreParagraphTip =>
      'Restore original paragraph. Restores the text from the PPTX file. Your correction for this paragraph is lost.';

  @override
  String get deckBackCurrentTip =>
      'Back to current file. Leaves the comparison and shows the file that is on the card now. Nothing is replaced.';

  @override
  String get deckReplaceFileTip => 'Replace file. Asks for a file, then this card uses it. The screens do not change.';

  @override
  String get deckReviewCloseTip => 'Close. Closes this window after your edits are saved. Asks first if a save failed.';

  @override
  String get deckUploadTip =>
      'Import presentation. Asks for a PDF or PPTX file and adds it to this segment. The screens do not change.';

  @override
  String get deckPickAnotherTip =>
      'Replace presentation file. Asks for another PDF or PPTX file for this card. The card keeps its position and title.';

  @override
  String get deckPickRetryTip =>
      'Select presentation. Asks for a PDF or PPTX file for this card. The card keeps its position and title.';

  @override
  String get deckVideoImportTip =>
      'Import video… Copies a video from this computer into the media library. The card does not change until you place the video.';

  @override
  String get deckVideoCanvaTip =>
      'Import from Canva. Copies a video from Canva into the media library. The card does not change until you place the video.';

  @override
  String get deckVideoCanvaMediaTip =>
      'Media from Canva. Copies a video from Canva into the media library. The card does not change until you place the video.';

  @override
  String get deckVideoDriveTip =>
      'Import from Google Drive. Copies a video from Google Drive into the media library. The card does not change until you place the video.';

  @override
  String get deckVideoReloadTip => 'Retry preview. Loads the list of videos again. Nothing else changes.';

  @override
  String deckVideoRemoveTip(String name) {
    return 'Remove $name. Takes this video out of the card. The file stays in the media library. Undo restores it.';
  }

  @override
  String get deckVideoEarlierTip =>
      'Move earlier. Moves the selected slide or video one place earlier and saves at once. Undo moves it back.';

  @override
  String get deckVideoLaterTip =>
      'Move later. Moves the selected slide or video one place later and saves at once. Undo moves it back.';

  @override
  String libraryUsesTip(String label) {
    return '$label. Opens a list of the cards that use this item. The screens do not change.';
  }

  @override
  String libraryOpenUseTip(String name, String segment) {
    return 'Open $name in $segment. Goes to this card in its rundown. The screens do not change.';
  }

  @override
  String libraryAddMenuTip(String label) {
    return '$label. Opens a list of rundowns and segments. Nothing is added until you choose one.';
  }

  @override
  String libraryAddToTip(String segment) {
    return 'Add to $segment. Adds it as a card in this segment. The screens do not change.';
  }

  @override
  String get readingGoTextTip =>
      'Go to text. Moves to this part in the text box so you can edit it. Nothing changes until you type.';

  @override
  String get readingBothScreensTip =>
      'Show both screens. Returns to the preview of both screens. The screens do not change.';

  @override
  String get readingBackSlidesTip => 'Back to slides. Returns to the list of slides. The screens do not change.';

  @override
  String get lyricEnlargeTip =>
      'Enlarge one screen. Shows the preview of one screen in a larger size here. The screens do not change.';

  @override
  String get readingSaveCardTip =>
      'Save to card. Saves the reading in the library and uses it on this card. The screens do not change.';

  @override
  String get readingSaveChangesTip =>
      'Save changes. Saves the reading in the library. Cards that use it get the new text. It cannot save while the reading is on the screens.';

  @override
  String get readingSaveLibraryTip => 'Save to library. Saves this reading in the library. The screens do not change.';

  @override
  String readingAddTip(String segment) {
    return 'Add to $segment. Saves this reading in the library and adds it as a card in $segment. The screens do not change.';
  }

  @override
  String get lyricPasteCancelTip => 'Cancel. Closes the paste box without using the text. Nothing is saved.';

  @override
  String get lyricPasteApplyTip =>
      'Apply. Puts the pasted lines into this language. Nothing is saved until you select Save changes.';

  @override
  String lyricPasteTip(String label) {
    return 'Paste lyrics · $label. Opens a box to paste the lines for this language. Nothing changes until you select Apply.';
  }

  @override
  String get lyricAddLanguageTip =>
      'Add language. Adds a column for another language and opens the paste box. Nothing is saved until you select Save changes.';

  @override
  String get lyricFindGapTip => 'Find empty line. Moves to the next empty line in the lyrics. Nothing changes.';

  @override
  String get lyricSaveTip =>
      'Save changes. Saves the lyrics of all languages in the song library. It cannot save while the song is on the screens.';

  @override
  String get refineTip =>
      'Refine lyrics. Checks spelling, the chorus and slide breaks. The lyrics change only if you accept a suggestion.';

  @override
  String get lyricOptionsTip =>
      'Review options. Check words and spelling or fit lyrics to slides. The lyrics change only if you accept a suggestion.';

  @override
  String get lyricReviewCancelTip => 'Cancel review. Stops the check that is running. The lyrics stay as they are.';

  @override
  String get lyricReviewPrevTip => 'Previous suggestion. Shows the previous suggestion. The lyrics do not change.';

  @override
  String get lyricReviewNextTip => 'Next suggestion. Shows the next suggestion. The lyrics do not change.';

  @override
  String get lyricSuggestionsCloseTip =>
      'Close review. Closes the suggestions. Suggestions you did not accept are not used.';

  @override
  String get clipReplaceTip =>
      'Replace file. Opens the media list to choose another file for this card. The screens do not change.';

  @override
  String get clipAudioTip =>
      'Audio. Shows or hides the volume and fade settings. Nothing changes until you select Apply to card.';

  @override
  String get clipGoStartTip =>
      'Go to clip start. Moves the preview to the start point you set. The clip does not change.';

  @override
  String get clipGoEndTip => 'Go to clip end. Moves the preview to the end point you set. The clip does not change.';

  @override
  String clipPlayTip(String name) {
    return '$name. Plays the selected part here with no sound. The screens do not change.';
  }

  @override
  String get clipPauseTip => 'Pause. Stops the silent preview here. The screens do not change.';

  @override
  String get clipCancelTip => 'Cancel. Closes this window. Asks first if you changed the playback.';

  @override
  String get clipApplyTip =>
      'Apply to card. Saves these playback settings on this card and closes the window. You can change them again at any time.';

  @override
  String get clipTimingCancelTip => 'Cancel. Closes the timing settings without saving. The card does not change.';

  @override
  String get clipTimingApplyTip => 'Apply to card. Saves this timing on the card. You can change it again at any time.';

  @override
  String get pasteCancelTip => 'Cancel. Closes this window without saving. Asks first if you typed something.';

  @override
  String pasteAddTip(String segment) {
    return 'Add to $segment. Adds your text as a card in $segment. The screens do not change.';
  }

  @override
  String get pastePagesTip => 'Slide previews. Shows how the song splits into slides. The screens do not change.';

  @override
  String get pasteSettingsTip =>
      'Lyric settings. Shows or hides the settings for splitting lyrics into slides. The screens do not change.';

  @override
  String pasteLinesTip(String name) {
    return '$name. Sets how many lines go on each slide. The preview changes and nothing is saved yet.';
  }

  @override
  String get pasteRestoreTip =>
      'Restore original lyrics. Restores the lyrics as you first pasted them. Your edits in this window are lost.';

  @override
  String pasteGoLineTip(int line) {
    return 'Go to line $line. Selects that line in the lyrics. Nothing changes.';
  }

  @override
  String pasteAddSongTip(String segment) {
    return 'Add to $segment. Saves the song in the library and adds it as a card in $segment. The screens do not change.';
  }

  @override
  String get pasteOpenSongTip =>
      'Edit lyrics. Continues with the song that is already saved in the library. The screens do not change.';

  @override
  String pasteSaveSongTip(String library) {
    return 'Save in $library. Saves the new song in that library and closes this window. The screens do not change.';
  }

  @override
  String get pasteLyricsTip => 'Lyrics. Returns to the lyrics text. Nothing changes.';

  @override
  String get segSafeTip => 'Safe area. Shows or hides the safe area frame on the preview. The screens do not change.';

  @override
  String get segSamplePrevTip =>
      'Previous sample. Shows the previous sample card in the preview. The screens do not change.';

  @override
  String get segSampleNextTip => 'Next sample. Shows the next sample card in the preview. The screens do not change.';

  @override
  String get segPositionResetTip =>
      'Reset position and size. Moves this box to its default place and size. Nothing is saved until you save the segment.';

  @override
  String get segReloadTip => 'Reload media library. Loads the list of files again. Nothing is deleted.';

  @override
  String get segImportMusicTip =>
      'Add audio. Copies an audio file you choose into the media library and adds it to this segment. Nothing is saved until you save the segment.';

  @override
  String segFollowTip(String name) {
    return 'Use segment timing. Makes $name follow the timing of the segment. Nothing is saved until you save the segment.';
  }

  @override
  String segFollowUndoTip(String name) {
    return 'Undo. Takes back the choice to use segment timing for $name. Nothing is saved yet.';
  }

  @override
  String segTrackUpTip(String name) {
    return 'Move $name up. Moves it one place up in the music list. Nothing is saved until you save the segment.';
  }

  @override
  String segTrackDownTip(String name) {
    return 'Move $name down. Moves it one place down in the music list. Nothing is saved until you save the segment.';
  }

  @override
  String removeTrackTip(String name) {
    return 'Remove $name. Takes this track out of the music list. The file stays in the media library. Nothing is saved until you save the segment.';
  }

  @override
  String get segReviewTimeTip => 'Preview countdown. Shows the countdown in the preview. The screens do not change.';

  @override
  String get segReviewEndTip => 'Preview end message. Shows the end message in the preview. The screens do not change.';

  @override
  String get segDiscardTip => 'Discard changes. Closes the editor and drops your edits. You cannot undo this.';

  @override
  String get segKeepTip => 'Keep editing. Returns to the editor. Your edits stay.';

  @override
  String get segRestoreTip =>
      'Restore saved segment settings. Restores the saved settings in this editor. Asks first if you changed something.';

  @override
  String get segCancelTip => 'Cancel. Closes the editor. Asks first if you changed something.';

  @override
  String get segSaveTip =>
      'Save segment. Saves these settings for all cards in this segment. The screens do not change now.';

  @override
  String get segSaveStartTip =>
      'Save & start countdown. Saves the segment and starts the countdown on the screens now.';

  @override
  String get segSaveStopTip => 'Save & stop countdown. Saves the segment and stops the countdown on the screens now.';

  @override
  String get segSaveUpdateTip =>
      'Save & update countdown. Saves the segment and changes the running countdown on the screens now.';

  @override
  String get orderOpenTip => 'Song order. Shows the verses, choruses and repeats. The screens do not change.';

  @override
  String get orderOnceTip =>
      'Lyric order without repeats. Uses the order of the lyrics without repeats. Undo order change restores the previous order.';

  @override
  String get orderUseLibraryTip =>
      'Use library order. This card follows the song order in the library. Undo order change restores the previous order.';

  @override
  String orderPickTip(String order) {
    return '$order. Shows the available song orders. Press Esc to close the list without a change.';
  }

  @override
  String get orderUndoTip =>
      'Undo order change. Restores the song order from before your last change. It saves at once.';

  @override
  String get orderAddMenuTip =>
      'Add section. Opens a list of sections to add to the order. Nothing is added until you choose one.';

  @override
  String get orderRepeatTip =>
      'Repeat. Puts another copy of this section right after it. Undo order change removes the copy.';

  @override
  String get orderInsertNextTip =>
      'Add after the live section. Puts another copy of this section right after the live one. Undo order change removes the copy.';

  @override
  String get orderAddTwoTip =>
      'Repeat twice more. Puts two more copies of this section right after it. Undo order change removes the copies.';

  @override
  String get orderEarlierTip =>
      'Move up. Moves this section one place up in the song order. Undo order change moves it back.';

  @override
  String get orderLaterTip =>
      'Move down. Moves this section one place down in the song order. Undo order change moves it back.';

  @override
  String get orderTakeOutTip =>
      'Remove from order. Takes this section out of the order, not out of the song. Undo order change restores it.';

  @override
  String get entranceResetTip =>
      'Reset duration and motion. Sets the duration and motion back to the defaults. Ctrl+Z restores your values.';

  @override
  String get entrancePreviewTip =>
      'Preview animation. Plays the animation in the small preview. The screens do not change.';

  @override
  String overlayToggleTip(String name) {
    return '$name. Shows or hides it in the preview only. The screens do not change.';
  }

  @override
  String get sampleBackTip =>
      'Previous sample. Shows the previous sample slide in the preview. The screens do not change.';

  @override
  String get sampleNextTip => 'Next sample. Shows the next sample slide in the preview. The screens do not change.';

  @override
  String get editStageTip =>
      'Edit Stage layout. Opens the Stage layout of this preset in the editor. Your unsaved changes stay.';

  @override
  String lyricPositionTip(String name) {
    return '$name. Moves the text to this position on the slide. Ctrl+Z moves it back.';
  }

  @override
  String get replaceTip =>
      'Replace. Replaces this picture with a file that you choose. Ctrl+Z restores the old picture.';

  @override
  String get removePictureTip => 'Remove. Takes the picture off this element. Ctrl+Z restores it.';

  @override
  String get layerBackTip => 'Move layer back. Puts the selected layer one step behind. Ctrl+Z moves it forward again.';

  @override
  String get layerForwardTip =>
      'Move layer forward. Puts the selected layer one step in front. Ctrl+Z moves it back again.';

  @override
  String get removeLayerTip => 'Remove. Takes the selected layer out of this style. Ctrl+Z restores it.';

  @override
  String get browseFileTip =>
      'Select local file. Adds the file that you choose to the media library and uses it. The original file does not change.';

  @override
  String get openInEditorTip =>
      'Open in editor. Loads this saved version into the editor as a draft. Nothing is saved until you select Save preset.';

  @override
  String get closeCompareTip => 'Close comparison. Returns to the editor. Nothing changes.';

  @override
  String get layoutRefreshTip => 'Retry preview. Loads the preview again. The screens do not change.';

  @override
  String get backToEditorTip => 'Back to editor. Closes the large preview. Nothing changes.';

  @override
  String get prevSlideTip => 'Previous slide. Shows the previous slide in the preview. The screens do not change.';

  @override
  String get nextSlideTip => 'Next slide. Shows the next slide in the preview. The screens do not change.';

  @override
  String showElementTip(String name) {
    return 'Show $name. Makes this element visible on this screen again. Ctrl+Z hides it again.';
  }

  @override
  String hideElementTip(String name) {
    return 'Hide $name. Takes this element off this screen. Ctrl+Z shows it again.';
  }

  @override
  String get unlockTip =>
      'Unlock position and size. Lets you move and resize this element again. Ctrl+Z locks it again.';

  @override
  String get lockTip => 'Lock position and size. Stops this element from being moved or resized. Ctrl+Z unlocks it.';

  @override
  String outputBackToTip(String screen) {
    return 'Back to $screen. Closes the overview of all screens. Nothing changes.';
  }

  @override
  String get overviewTip =>
      'All screens. Shows the screens together so you can compare them. Nothing changes on the screens.';

  @override
  String get compareScreensTip =>
      'Compare screens. Shows the screens together so you can compare them. Nothing changes on the screens.';

  @override
  String get oneScreenTip => 'Show one screen. Returns to one screen at a time. Nothing changes on the screens.';

  @override
  String get enlargeTip => 'Enlarge preview. Opens the preview in a large view. Nothing changes.';

  @override
  String get slideBreaksTip =>
      'Slide breaks. Shows or hides the controls for where the verse splits into slides. Nothing changes until you save.';

  @override
  String get addElementTip => 'Add element. Opens a list of elements to add. Nothing is added until you pick one.';

  @override
  String addItemTip(String name) {
    return '$name. Adds this element to the layout. Ctrl+Z removes it.';
  }

  @override
  String get elementDetailsTip => 'View details. Opens the settings of this element. Nothing changes.';

  @override
  String get copyTextStyleTip =>
      'Copy text style. Remembers the font and style of this text. Nothing changes on the screens.';

  @override
  String get pasteTextStyleTip =>
      'Paste text style. Gives this text the copied font and style. Ctrl+Z restores the old style.';

  @override
  String get duplicateElementTip =>
      'Duplicate element. Adds a copy of this element next to it. Ctrl+Z removes the copy.';

  @override
  String get deleteElementTip => 'Delete element. Removes this element from the layout. Ctrl+Z restores it.';

  @override
  String get designsTitle => 'Ready-made elements';

  @override
  String get designsOpenTip =>
      'Ready-made elements. Opens a gallery of designs for names, titles, Bible verses, announcements and countdowns. Nothing is added until you select one.';

  @override
  String get designsHint =>
      'Select one to add it. Names and titles come from the rundown on air, and the verse comes from the Bible slide. You can change the colour, size and font of each part.';

  @override
  String get designsSpeaker => 'Speaker name';

  @override
  String get designsSermon => 'Sermon title';

  @override
  String get designsVerse => 'Bible verse';

  @override
  String get designsSong => 'Songs';

  @override
  String get designsBroadcast => 'Livestream';

  @override
  String get designsNotice => 'Announcements and offering';

  @override
  String get designsBefore => 'Before the service';

  @override
  String get designGlass => 'Glass';

  @override
  String get designPorcelain => 'Porcelain';

  @override
  String get designElegant => 'Elegant';

  @override
  String get designUnderline => 'Underline';

  @override
  String get designFrame => 'Frame';

  @override
  String get designEditorial => 'Editorial';

  @override
  String get designCinema => 'Cinema';

  @override
  String get designTitleLower => 'Title at the bottom';

  @override
  String get designVerseLabel => 'Verse label';

  @override
  String get designVerseCenter => 'Centred verse';

  @override
  String get designVerseCard => 'Reading card';

  @override
  String get designQuote => 'Quote';

  @override
  String get designSongTag => 'Song title';

  @override
  String get designSegmentTag => 'Segment tag';

  @override
  String get designLiveBadge => 'LIVE badge';

  @override
  String get designTicker => 'News ticker';

  @override
  String get designAnnouncement => 'Announcement card';

  @override
  String get designQris => 'Offering QR code';

  @override
  String get designCountdown => 'Countdown';

  @override
  String get designWelcome => 'Welcome';

  @override
  String get designParts => 'Parts';

  @override
  String designPartTip(String name) {
    return '$name. Selects this part so that you can change it. Nothing changes on the screens.';
  }

  @override
  String get designDelete => 'Delete the full element';

  @override
  String get designDeleteTip =>
      'Delete the full element. Removes all parts of this ready-made element from the layout. Ctrl+Z restores them.';

  @override
  String get designFill => 'Fill from the rundown';

  @override
  String get designFillHint =>
      'On the screens, the card on air gives this text. The text below is only an example for the editor. If the card has no value, this text does not show.';

  @override
  String get designFieldTyped => 'Typed text';

  @override
  String get designFieldSpeaker => 'Speaker';

  @override
  String get designFieldTopic => 'Title or topic';

  @override
  String get designFieldSegment => 'Segment name';

  @override
  String get designFieldInitials => 'Speaker initials';

  @override
  String get designFieldTitle => 'Card name';

  @override
  String get designFieldService => 'Service name';

  @override
  String get designFieldClock => 'Current time';

  @override
  String get designFieldCountdown => 'Segment countdown';

  @override
  String get designFieldLines => 'Typed lines, one at a time';

  @override
  String get designFillServiceHint =>
      'On the screens, the name of the service on air gives this text. The text below is only an example for the editor.';

  @override
  String get designFillClockHint =>
      'On the screens, this text shows the time of the booth computer. The text below is only an example for the editor.';

  @override
  String get designFillCountdownHint =>
      'On the screens, this text shows the time left on the countdown of the segment on air. Set the countdown in the segment. Without a countdown, this text does not show.';

  @override
  String get designFillLinesHint =>
      'Type one line for each announcement. On the screens, the lines show one at a time, each for 8 seconds.';

  @override
  String get hugFollow => 'Follow the text';

  @override
  String get hugTarget => 'Text to follow';

  @override
  String get hugAllText => 'All text of this element';

  @override
  String get hugSide => 'Position to the text';

  @override
  String get hugFill => 'Behind the text';

  @override
  String get hugLeft => 'Left of the text';

  @override
  String get hugRight => 'Right of the text';

  @override
  String get hugTop => 'Above the text';

  @override
  String get hugBottom => 'Below the text';

  @override
  String get hugTopLeft => 'Top-left corner';

  @override
  String get hugTopRight => 'Top-right corner';

  @override
  String get hugHeight => 'Same height as the text';

  @override
  String get hugSpace => 'Space from the text';

  @override
  String copyStageToTip(String screen) {
    return 'Copy to $screen. Replaces the Stage layout of $screen with this one. Ctrl+Z restores the old layout.';
  }

  @override
  String copyStyleToTip(String screen) {
    return 'Copy to $screen. Replaces the layout and background of $screen with this one. Ctrl+Z restores the old ones.';
  }

  @override
  String get restoreSavedTip =>
      'Restore saved layout. Restores the layout that was last saved for this screen. Ctrl+Z restores your changes.';

  @override
  String restoreScreenTip(String screen) {
    return 'Restore saved layout on $screen. Restores the layout that was last saved for $screen. Ctrl+Z restores your changes.';
  }

  @override
  String get previewExampleTip =>
      'Preview a picture or video. Lets you pick a picture or video to try in the preview. It is not saved.';

  @override
  String get pictureFitTip =>
      'Show whole picture. Fits the whole picture inside the screen. Ctrl+Z restores the old size.';

  @override
  String get pictureFillTip =>
      'Fill screen. Fills the whole screen and crops the edges of the picture. Ctrl+Z restores the old size.';

  @override
  String get resetFrameTip =>
      'Use the card’s framing. Removes the custom picture size and position on this screen. Ctrl+Z restores them.';

  @override
  String get pictureSizeTip =>
      'Picture size. Opens the size and position settings of the picture. Nothing changes until you edit them.';

  @override
  String textSettingsTip(String name) {
    return '$name. Opens the font, size and color settings of this text. Nothing changes until you edit them.';
  }

  @override
  String get marginsResetTip => 'Reset margins to 5%. Sets all four margins back to 5%. Ctrl+Z restores your values.';

  @override
  String get boldTip => 'Bold. Adds or removes bold for this text. Ctrl+Z undoes it.';

  @override
  String get italicTip => 'Italic. Adds or removes italic for this text. Ctrl+Z undoes it.';

  @override
  String get capsTip => 'Capitals. Shows this text in capital letters or as you typed it. Ctrl+Z undoes it.';

  @override
  String get fontForAllTip =>
      'Use this font across this screen. Gives every text element on this screen this font. Ctrl+Z restores the old fonts.';

  @override
  String get originalBoxesTip =>
      'Use the original text boxes. Removes your custom text boxes and layer settings on this screen. Ctrl+Z restores them.';

  @override
  String get placeTip => 'Position on screen. Opens nine positions for this element. Nothing moves until you pick one.';

  @override
  String get editCardLayoutTip =>
      'Edit this card’s layout. Opens the layout editor for this card. Nothing changes until you save.';

  @override
  String editPresetTip(String name) {
    return 'Edit preset “$name”. Opens this preset in the layout editor. Nothing changes until you save there.';
  }

  @override
  String useAutoTip(String name) {
    return 'Use default preset “$name”. Removes the preset that you chose for this slide. You can choose it again later.';
  }

  @override
  String get sameChangeTip =>
      'Apply to matching slides. Gives the matching text boxes on other slides the same position and style. Ctrl+Z restores the old ones.';

  @override
  String get addTextTip => 'Text. Adds a text box to this slide. Ctrl+Z removes it.';

  @override
  String get addPictureTip => 'Picture. Adds a picture file that you choose to this slide. Ctrl+Z removes it.';

  @override
  String get stagePictureTip => 'Picture. Adds a picture file that you choose to this Stage layout. Ctrl+Z removes it.';

  @override
  String get addToStageTip =>
      'Add. Opens a list of elements to add to this Stage layout. Nothing is added until you pick one.';

  @override
  String get discardEditsTip => 'Discard changes. Drops every change that is not applied yet. Ctrl+Z restores them.';

  @override
  String get applyTip =>
      'Apply. Saves the changes and updates the screens that use them. Undo restores the previous settings.';

  @override
  String get savePresetTip =>
      'Save preset. Saves your changes to this preset. Screens on air that use it change at once.';

  @override
  String get lockAgainTip => 'Lock again. Locks editing during the service. Your unsaved changes stay.';

  @override
  String get presetBackTip => 'Back to preset. Returns to the preset that you were editing. Your changes stay.';

  @override
  String get presetDefaultsTip =>
      'Defaults by content type. Shows which preset each type of content uses by default. Changes there save immediately.';

  @override
  String get createCopyTip =>
      'Create a copy. Saves a copy of this preset under the new name. The original does not change.';

  @override
  String get renamePresetTip => 'Rename. Saves the new name for this preset. Its layout does not change.';

  @override
  String backAskTip(String name) {
    return '$name. Returns to the previous step. It asks first when you have unsaved changes.';
  }

  @override
  String saveFirstTip(String name) {
    return '$name. Save or discard your changes first. Nothing is lost.';
  }

  @override
  String get previousVersionsTip =>
      'Previous versions. Shows the saved older versions of this preset. Nothing changes until you open one and save.';

  @override
  String get discardPresetTip => 'Discard changes. Drops every unsaved change to this preset. You cannot undo this.';

  @override
  String get keepEditingTip => 'Keep editing. Closes this question and returns to the editor. Your changes stay.';

  @override
  String get discardLeaveTip =>
      'Discard changes. Drops every unsaved change, then leaves this preset. You cannot undo this.';

  @override
  String get loadLatestTip =>
      'Discard changes and reload. Drops your unsaved changes and loads the latest saved preset. You cannot undo this.';

  @override
  String get stageDefaultsTip =>
      'Stage layout. Shows or hides the Stage layout choices for each type of content. The screens do not change.';

  @override
  String get presetDetailsTip =>
      'Layers and styles. Shows or hides the layer and style settings of this preset. The screens do not change.';

  @override
  String get screenAudienceTip => 'Audience. Shows the Audience screen in the editor. The screens do not change.';

  @override
  String get screenBroadcastTip => 'Broadcast. Shows the Broadcast screen in the editor. The screens do not change.';

  @override
  String get screenStageTip => 'Stage. Shows the Stage screen in the editor. The screens do not change.';

  @override
  String get usePresetStyleTip =>
      'Use preset text style. Gives this screen the text style and dark band of the preset. Ctrl+Z restores the old style.';

  @override
  String get renameDraftTip => 'Rename. Lets you type a new name. The new name takes effect when you select Apply.';

  @override
  String get addPresetTip =>
      'Add preset. Asks for a name, then saves a copy of this preset. The original does not change.';

  @override
  String get loadPresetsTip =>
      'Reload display presets. Loads the list of presets from the booth again. Nothing else changes.';

  @override
  String get addOutputTip =>
      'Add output. Adds an output to the list. The screens do not change until you select Apply.';

  @override
  String get addNdiTip =>
      'Add NDI output. Adds an NDI output to the list. The screens do not change until you select Apply.';

  @override
  String get addDisplayTip =>
      'Add display output. Adds an output for a monitor to the list. The screens do not change until you select Apply.';

  @override
  String get removeOutputTip => 'Remove. Takes this output out of the list when you select Apply. Ctrl+Z restores it.';

  @override
  String get removeOutputBtnTip =>
      'Remove output. Takes this output out of the list when you select Apply. Ctrl+Z restores it.';

  @override
  String get advancedOutputTip =>
      'Advanced settings. Shows the width and height for this output. The screens do not change.';

  @override
  String get advancedAlphaTip =>
      'Advanced settings. Shows the alpha setting for this output. The screens do not change.';

  @override
  String get scrFrameRateTip =>
      'Frame rate for all outputs. Select the frame rate of the video mixer. The screens change when you select Apply.';

  @override
  String archivedTip(String name) {
    return '$name. Shows or hides the archived presets. Nothing changes.';
  }

  @override
  String get confirmKeepTip => 'Closes this question. Nothing changes.';

  @override
  String get renameSaveTip => 'Save name. Saves the new name at the booth. You can rename it again later.';

  @override
  String get renameKeepTip =>
      'Keep saved name. Closes the editor and drops your draft. The saved name does not change.';

  @override
  String get renameReplaceTip =>
      'Replace with draft. Saves your draft as the name. The name that is saved now is replaced.';

  @override
  String get renameRetryTip => 'Retry save. Sends your draft to the booth again. Your draft stays until it is saved.';

  @override
  String renameSourceTip(String name) {
    return 'Use original title. Puts “$name” in the box. It is not saved until you select Save name.';
  }

  @override
  String get readingApplyTip => 'Apply. Saves this manuscript on the card. You can edit it again.';

  @override
  String get readingManuscriptTip =>
      'PIC manuscript. Opens a box to write the reading for this card. Nothing is saved until you select Apply.';

  @override
  String get readingEditTip =>
      'PIC manuscript. Opens the manuscript so you can edit it. Nothing is saved until you select Apply.';

  @override
  String get readingCopyTip =>
      'Copy text. Copies the manuscript to the clipboard. The card and the screens do not change.';

  @override
  String get readingPrepareTip =>
      'Prepare slides. Opens the add text step with this manuscript. The card does not change until you add the slides.';

  @override
  String frBackTip(String step) {
    return 'Back: $step. Returns to the previous step. Your choices stay.';
  }

  @override
  String frNextTip(String step) {
    return 'Next: $step. Goes to the next step. Nothing is saved yet.';
  }

  @override
  String get frSaveTip =>
      'Save settings. Saves your choices on this computer and goes to the last step. You can change them later in Settings.';

  @override
  String get frSaveImportTip =>
      'Save and import. Saves your settings, then imports the library. Your original files do not change.';

  @override
  String get frRetrySaveTip => 'Retry save. Tries to save your settings again. Your choices stay on this page.';

  @override
  String get frStartTip => 'Start myPresenter. Closes this guide and opens the app. Your settings are saved.';

  @override
  String get frIdentifyTip =>
      'Identify displays. Shows each display\'s number for 3 seconds. The number covers the picture on that display.';

  @override
  String frOperatorHereTip(int n) {
    return 'Use display $n for the operator. Makes display $n the operator screen. It is saved when you save your settings.';
  }

  @override
  String frRemoveOutputTip(String name) {
    return 'Remove $name. Takes this NDI output out of the list. Add it again with Add NDI output.';
  }

  @override
  String get frAddNdiTip =>
      'Add NDI output. Adds one more NDI output to the list. It is saved when you save your settings.';

  @override
  String get setTestToneTip =>
      'Play test sound. Plays a short tone on the audio device you chose. People in the room can hear it.';

  @override
  String get setShowTokenTip => 'Show. Shows the token on this screen. Anyone who sees the screen can read it.';

  @override
  String get setHideTokenTip => 'Hide. Hides the token. The token does not change.';

  @override
  String get setCopyTip => 'Copy. Copies the token to the clipboard. Share it only with people you trust.';

  @override
  String get setCopiedTip =>
      'Token copied. Copies the token to the clipboard again. Share it only with people you trust.';

  @override
  String get healthRecheckTip =>
      'Recheck system. Checks the booth again and updates this list. Nothing on the screens changes.';

  @override
  String healthSafeFixesTip(int n) {
    return 'Apply safe fixes ($n). Applies every safe fix in this list. Live outputs and the stream do not change.';
  }

  @override
  String get healthFixTip =>
      'Apply fix. Applies the fix that is described here. If you can reverse the fix, Undo appears.';

  @override
  String get healthUndoTip => 'Undo. Restores the setting that this fix changed.';

  @override
  String get healthShowStepsTip => 'Show steps. Shows the steps that you do yourself to fix this. Nothing changes.';

  @override
  String get healthHideStepsTip => 'Hide steps. Hides the steps. Nothing changes.';

  @override
  String get signalPathTip => 'Signal path. Shows or hides the NDI readings for this source. Nothing changes.';

  @override
  String get signalTestTip =>
      'Test NDI in Preview. Two numbered frames replace the picture on the input for up to two seconds. Keep the input in OBS Preview, not in Program.';

  @override
  String get signalTestingTip => 'Checking both frames… The test frames are on the input now. Wait for the result.';

  @override
  String get signalCaptureTip =>
      'Preview OBS Program. Takes one picture of the OBS Program output and shows it below. The screens do not change.';

  @override
  String get helpPracticeTip =>
      '5-minute practice. Opens a sample service with sample slides. Nothing goes to the room or the stream.';

  @override
  String get helpAskTip =>
      'Ask. Sends your question to the assistant. The assistant only proposes changes. Nothing changes until you select Run.';

  @override
  String get helpNewTip => 'New conversation. Clears this conversation. An open proposal is dropped and not run.';

  @override
  String get helpKeepCardTip => 'Cancel. Keeps the card in the rundown. Nothing changes.';

  @override
  String get helpRunConfirmTip => 'Run. Asks you to confirm first. This proposal removes a card from the rundown.';

  @override
  String get helpRemoveCardTip =>
      'Remove card. Runs the proposal and removes the card from the rundown. Select Cancel to keep it.';

  @override
  String get helpCancelTip => 'Cancel. Drops this proposal without running it. Nothing changes.';

  @override
  String helpPageTip(String title) {
    return '$title. Opens this guide page. Nothing changes.';
  }

  @override
  String get helpOtherTip => 'Other problems. Returns to the list of problems. An open fix is dropped and not run.';

  @override
  String get helpAskAssistantTip =>
      'Ask the assistant. Sends this problem to the assistant. The assistant only proposes a fix. You decide whether to run it.';

  @override
  String get canvaEarlierTip => 'Previous page. Shows the previous page of this Canva design. Nothing is imported yet.';

  @override
  String get canvaLaterTip => 'Next page. Shows the next page of this Canva design. Nothing is imported yet.';

  @override
  String get checkReplaceBackgroundTip =>
      'Replace background. Opens the library to choose a new background. Every card that uses the missing file gets it.';

  @override
  String get checkReplaceFileTip =>
      'Replace file. Opens the library to choose another file. Every card that uses the missing file gets it.';

  @override
  String get checkFindFileTip =>
      'Find file… Opens a file chooser. Every card that uses the missing file gets the file that you choose.';

  @override
  String get mediaChangeLinkTip => 'Change link. Returns to the link box. Nothing is imported.';

  @override
  String get canvaCheckCloseTip => 'Close. Closes this window and stops the check. Nothing is imported.';

  @override
  String get driveBackgroundTip =>
      'Continue in background. Closes this window while the import goes on. Find the file in the library when it finishes.';

  @override
  String get canvaPagesCheckTip => 'Check pages. Reads the Canva link and shows its pages. Nothing is imported yet.';

  @override
  String get driveImportGoTip =>
      'Import. Gets the file from Google Drive and puts it in the library. Your file in Google Drive does not change.';

  @override
  String get canvaImportVideoTip =>
      'Import video. Gets this page as a video and puts it in the library. Your Canva design does not change.';

  @override
  String get canvaImportPosterTip =>
      'Import poster. Gets this page as a picture and puts it in the library. Your Canva design does not change.';

  @override
  String get canvaBackgroundTip =>
      'Continue in background. Closes this panel while Canva keeps preparing the slides. Select Canva again to see the progress.';

  @override
  String get importDoneTip => 'Done. Closes this panel. The imported slides stay in the library.';

  @override
  String get importChooseTip =>
      'Choose… Opens a file chooser for a PDF or PowerPoint file. Nothing is imported until you select Import.';

  @override
  String get importDriveTip =>
      'Google Drive. Switches to a link box for a file on Google Drive. Nothing is imported yet.';

  @override
  String get importCanvaTip => 'Canva. Switches to a link box for a Canva design. Nothing is imported yet.';

  @override
  String importLibraryTip(String name) {
    return '$name. Saves the imported file in the library $name. Nothing is imported yet.';
  }

  @override
  String get importPrepareTip =>
      'Prepare slides. Reads the Canva link and builds slides in the library. Your Canva design does not change.';

  @override
  String get importGoTip =>
      'Import. Converts the file into slides and saves them in the library. The original file does not change.';

  @override
  String get planImportTip =>
      'Import presentation… Opens the import panel for a PDF, a PowerPoint file or a link. Nothing is imported until you start it.';

  @override
  String get planAllTip => 'All. Lists the presentations of every library. Nothing changes.';

  @override
  String planLibraryTip(String name) {
    return '$name. Lists only the presentations of this library. Nothing changes.';
  }

  @override
  String planLibraryMenuTip(String name) {
    return '$name. Opens the list of libraries. Choose one to filter the results.';
  }

  @override
  String get planAddHitTip => 'Add. Adds this item to the rundown after the selected card. The screens do not change.';

  @override
  String get planAddSectionTip =>
      'Add segment. Opens a row to type the segment name. Nothing is added until you press Enter.';

  @override
  String get planAddNoteTip =>
      'Add Stage note. Opens a row to type a note for the Stage screen. Nothing is added until you press Enter.';

  @override
  String get planCheckTip =>
      'Readiness. Checks this rundown for missing files and slide problems. The rundown does not change.';

  @override
  String get planEveryGroupTip =>
      'Lyric order without repeats. Plays every section of the song once on this card. Other cards do not change.';

  @override
  String planArrangementDefaultTip(String name) {
    return '$name (song default). Uses the song order from the library on this card. Other cards do not change.';
  }

  @override
  String planArrangementTip(String name) {
    return '$name. Uses this song order on this card only. The song in the library does not change.';
  }

  @override
  String get moveShowTip => 'Show. Shows the recovery code on this screen. Anyone who sees the screen can read it.';

  @override
  String get moveHideTip => 'Hide. Hides the recovery code. The code does not change.';

  @override
  String get moveCopyTip => 'Copy. Copies the code to the clipboard. Share it only with people you trust.';

  @override
  String get moveCopiedTip => 'Copied. Copies the code to the clipboard again. Share it only with people you trust.';

  @override
  String get movePauseTip => 'Pause. Pauses cloud backup on this computer. Select Resume sync to start it again.';

  @override
  String get moveResumeTip => 'Resume sync. Starts cloud backup again on this computer. Nothing is deleted.';

  @override
  String get moveLoginTip =>
      'Check Login Items. Opens the Login Items settings of macOS. Allow myPresenter there so that sync can run.';

  @override
  String get moveSyncTip =>
      'Sync now. Copies text, settings and media for the selected service to the cloud backup. Files on this computer do not change.';

  @override
  String get moveCancelTip => 'Cancel. Stops the transfer that is running. Nothing is deleted from the old computer.';

  @override
  String get moveBrowseTip => 'Browse. Opens a folder chooser. Nothing is copied yet.';

  @override
  String get moveBackTip => 'Back. Returns to the list of methods. Nothing is copied.';

  @override
  String get moveAcceptTip =>
      'Restore on this computer. Copies the booth from the old computer to this one. The old computer keeps its files.';

  @override
  String get moveBeginTip =>
      'Start transfer. Copies this booth to the new computer by the method you chose. Your files here stay as they are.';

  @override
  String get moveRoutineTip =>
      'Routine cloud backup. Switches to restoring from the routine cloud backup. Nothing is restored yet.';

  @override
  String get moveTextTip =>
      'Restore text and settings only. Switches to restoring lyrics, liturgy, rundowns and settings only. Nothing is restored yet.';

  @override
  String get moveLanguageTip =>
      'Language and library. Returns to the first step of the setup. Nothing is restored yet.';

  @override
  String get moveRestartTip =>
      'Restart myPresenter. Closes myPresenter now. Open it again to check displays, NDI and audio.';

  @override
  String get boothDisconnectTip =>
      'Disconnect. Asks first, then ends this device\'s access to this booth. The screens do not change.';

  @override
  String get boothCopyIdTip => 'Copy. Copies the access ID to the clipboard. Nothing else changes.';

  @override
  String get boothCopiedIdTip => 'ID copied. Copies the access ID to the clipboard again. Nothing else changes.';

  @override
  String get boothShowPasscodeTip => 'Show. Shows the passcode on this screen. Anyone who sees the screen can read it.';

  @override
  String get boothHidePasscodeTip => 'Hide. Hides the passcode. The passcode does not change.';

  @override
  String get boothMoreHistoryTip => 'Show all sessions. Lists every remote session in the history. Nothing changes.';

  @override
  String get boothLessHistoryTip => 'Show recent sessions. Lists only the six newest sessions. Nothing changes.';

  @override
  String get siteCopyTip => 'Copy link. Copies the website address to the clipboard. Nothing else changes.';

  @override
  String get siteCopiedTip => 'Link copied. Copies the website address to the clipboard again. Nothing else changes.';

  @override
  String get lockUnlockTip => 'Lets you edit during the service. Select Lock again to stop editing.';

  @override
  String get setDiscardTip => 'Discard changes. Drops the changes that wait for Apply. You cannot get them back.';

  @override
  String get setApplyTip =>
      'Apply. Saves the waiting changes and applies them to the booth now. Audio and connections can change during a service.';

  @override
  String get setImportTip =>
      'Import from ProPresenter. Asks first, then replaces the current library. The booth saves a backup first and the current slide stays on air.';

  @override
  String get setBackupSettingsTip =>
      'Backup settings. Shows or hides the backup folder and the number of backups to keep. Nothing changes.';

  @override
  String get setRestoreTip =>
      'Restore library. Asks first, then replaces the current library with this backup. The booth saves a backup of the current library first.';

  @override
  String get setAllBackupsTip => 'Show all backups. Lists every saved backup. Nothing changes.';

  @override
  String get setFewerBackupsTip => 'Show latest four. Lists only the four newest backups. Nothing changes.';

  @override
  String get standbyChooseTip =>
      'Select picture. Opens a file chooser. The picture you choose becomes the logo on the screens. It is saved at once.';

  @override
  String get standbyReplaceTip =>
      'Replace… Opens a file chooser. The picture you choose replaces the logo on the screens. It is saved at once.';

  @override
  String get standbyUseBlackTip =>
      'Use black. Removes the logo picture and uses a black screen. The picture file stays in the library.';

  @override
  String get setResetShortcutsTip =>
      'Restore defaults. Turns the mode shortcut and the letter keys back on. Other settings do not change.';

  @override
  String get setResetAppearanceTip =>
      'Restore defaults. Sets the text size to System and sets the contrast and motion options to off. Only the operator window changes.';

  @override
  String get setNewTokenTip =>
      'Replace token. Asks first, then makes a new API token. Apps that use the old token disconnect.';

  @override
  String get restartToUpdateTip =>
      'Restart to update. Closes myPresenter and opens it again with the new version. During a service it asks first.';

  @override
  String get setCheckUpdatesTip =>
      'Check for updates. Asks the update server if a new version exists. A new version is installed only when you restart.';

  @override
  String get discardPresetEditsTip =>
      'Discard changes. Drops every change to this preset that is not applied yet. You cannot undo this.';

  @override
  String get fontsOurs => 'myPresenter fonts';

  @override
  String get fontsSystem => 'On this computer';

  @override
  String get fontsUsed => 'Used in your library';

  @override
  String get fontsLyrics => 'Lyrics';

  @override
  String get fontsTitles => 'Titles';

  @override
  String get fontsVerses => 'Verses and quotes';

  @override
  String get fontsMissing => 'Not on this computer';

  @override
  String get fontsUsedMissing => 'Used, not on this computer';

  @override
  String get fontsSample => 'Grace and peace to you';

  @override
  String fontsTab(String name, int count) {
    return '$name ($count)';
  }

  @override
  String get fontPickerTip =>
      'Font. Opens a list of fonts with a sample of this text. The text changes only when you select a font.';

  @override
  String get fontsOursTip =>
      'myPresenter fonts. Shows the fonts that your library uses, then the fonts that come with myPresenter. The fonts of myPresenter look the same on all booths.';

  @override
  String get fontsSystemTip =>
      'On this computer. Shows the fonts on the booth computer. Another booth can show a different font.';

  @override
  String get bgLibrary => 'Backgrounds';

  @override
  String get bgOpenTip =>
      'Background. Opens all backgrounds with a moving preview. Nothing changes until you choose one.';

  @override
  String get bgFind => 'Find a background: cross, snow, blue';

  @override
  String get bgFindShort => 'Search';

  @override
  String get bgCategory => 'Category';

  @override
  String get bgAll => 'All backgrounds';

  @override
  String get bgAllShort => 'All';

  @override
  String get bgChurch => 'Made by your church';

  @override
  String get bgChurchYear => 'Church year';

  @override
  String get bgThemes => 'Themes and patterns';

  @override
  String get bgNow => 'now';

  @override
  String get bgTomorrow => 'tomorrow';

  @override
  String bgInDays(int days) {
    return 'in $days days';
  }

  @override
  String get bgClose => 'Close';

  @override
  String get bgCloseTip => 'Close. Closes this window. Nothing changes.';

  @override
  String get bgMake => 'Make a background';

  @override
  String get bgMakeTip => 'Make a background. Opens the background maker. The screens do not change.';

  @override
  String get bgEdit => 'Edit';

  @override
  String get bgEditTip => 'Edit. Opens this background in the maker. The songs that use it change when you save.';

  @override
  String get bgMakeFrom => 'Make your own from this';

  @override
  String get bgMakeFromTip => 'Make your own from this. Opens a copy in the maker. This background does not change.';

  @override
  String get bgDelete => 'Delete';

  @override
  String get bgDeleteTip => 'Delete. Removes this background from the library. Ctrl+Z restores it.';

  @override
  String bgDeleted(String name) {
    return 'Deleted: $name';
  }

  @override
  String get bgPickHint => 'Click a background to use it. Hold the pointer on one to see it move.';

  @override
  String get bgLibraryHint => 'To use this background, open a song card in the rundown and select Background.';

  @override
  String get bgVerse => 'Verse';

  @override
  String get bgChorus => 'Chorus';

  @override
  String get bgBridge => 'Bridge';

  @override
  String get bgPartTip => 'Part of the song. Shows how the background looks in this part. Only this preview changes.';

  @override
  String get bgPlay => 'Play';

  @override
  String get bgPlayTip => 'Play. Starts the motion in this preview. The screens do not change.';

  @override
  String get bgPause => 'Pause';

  @override
  String get bgPauseTip => 'Pause. Stops the motion in this preview. The screens do not change.';

  @override
  String get bgWordsVerse => 'To God be the glory,\ngreat things He has done';

  @override
  String get bgWordsChorus => 'Praise the Lord, praise the Lord,\nlet the earth hear His voice';

  @override
  String get bgWordsBridge => 'O come to the Father\nthrough Jesus the Son';

  @override
  String get bgName => 'Name of this background';

  @override
  String get bgUntitled => 'New background';

  @override
  String get bgStateNew => 'Not saved yet';

  @override
  String get bgStateChanged => 'Changes not saved';

  @override
  String get bgStateSaved => 'Saved';

  @override
  String get bgLeaveTip => 'Back to backgrounds. Closes the maker. It asks first when you have unsaved changes.';

  @override
  String get bgLeaveTitle => 'Close without saving?';

  @override
  String get bgLeaveBody => 'Your changes to this background will be lost.';

  @override
  String get bgLeaveKeep => 'Keep editing';

  @override
  String get bgLeaveAct => 'Discard changes';

  @override
  String get bgUndo => 'Undo';

  @override
  String get bgUndoTip => 'Undo (Ctrl+Z). Cancels the last change in this background. Ctrl+Y restores the change.';

  @override
  String get bgRedo => 'Redo';

  @override
  String get bgRedoTip => 'Redo (Ctrl+Y). Restores the change that you removed with Undo.';

  @override
  String get bgVary => 'Variations';

  @override
  String get bgVaryTip =>
      'Variations. Shows 18 other versions of this background. Nothing changes until you choose one.';

  @override
  String get bgSave => 'Save';

  @override
  String get bgSaveTip => 'Save (Ctrl+S). Keeps this background in your library. The songs that use it change too.';

  @override
  String get bgSaveUse => 'Save and use';

  @override
  String get bgSaveUseTip =>
      'Save and use. Keeps this background in your library and uses it here. Then the maker closes.';

  @override
  String bgSaved(String name) {
    return '“$name” saved';
  }

  @override
  String get bgNoPreview =>
      'The moving preview works only on the booth computer. Your changes and Save still work here.';

  @override
  String bgPeek(String name) {
    return 'Preview: $name';
  }

  @override
  String get bgWords => 'Example lyrics';

  @override
  String get bgWordsTip =>
      'Example lyrics. Shows or hides example words on this preview. The background does not change.';

  @override
  String get bgFull => 'Full screen';

  @override
  String get bgFullTip => 'Full screen. Shows only the preview. Esc returns to the settings.';

  @override
  String get bgFullOff => 'Close full screen';

  @override
  String get bgFullOffTip => 'Close full screen (Esc). Returns to the settings. Nothing changes.';

  @override
  String get bgLayers => 'Layers';

  @override
  String get bgFilters => 'Filters';

  @override
  String get bgColours => 'Colors';

  @override
  String get bgOwnColours => 'Your colors';

  @override
  String get bgColoursTip => 'Colors. Opens the colors of this background. Nothing changes until you change a setting.';

  @override
  String get bgWhole => 'Whole background';

  @override
  String get bgWholeName => 'Light and motion';

  @override
  String get bgWholeTip =>
      'Light, motion. Opens the settings for the whole background. Nothing changes until you change a setting.';

  @override
  String bgNodeTip(String name) {
    return '$name. Opens the settings of this part. Drag it to change the order.';
  }

  @override
  String bgWorkTip(String name) {
    return '$name. Opens the settings of this picture. Layers and filters go over it.';
  }

  @override
  String get bgAddLayer => 'Add a layer';

  @override
  String get bgAddLayerTip =>
      'Add a layer. Shows the patterns and objects that you can add. Nothing changes until you choose one.';

  @override
  String get bgAddFilter => 'Add a filter';

  @override
  String get bgAddFilterTip =>
      'Add a filter. Shows the filters for the whole picture. Nothing changes until you choose one.';

  @override
  String bgMostTip(int most) {
    return 'Add. This background has all $most already. Remove one first.';
  }

  @override
  String get bgSwapLayer => 'Replace this layer';

  @override
  String get bgSwapFilter => 'Replace this filter';

  @override
  String get bgSwap => 'Replace';

  @override
  String get bgSwapLayerTip =>
      'Replace. Shows other patterns and objects for this layer. Its position and colors stay.';

  @override
  String get bgSwapFilterTip => 'Replace. Shows other filters for this position. Nothing changes until you choose one.';

  @override
  String get bgStartFrom => 'Start from';

  @override
  String get bgObjects => 'Objects';

  @override
  String get bgThreePictures => 'This background already has three objects or pictures. Remove one to add another.';

  @override
  String get bgShelfClose => 'Close';

  @override
  String get bgShelfCloseTip => 'Close (Esc). Shows the ready backgrounds again. Your work stays.';

  @override
  String get bgApart => 'Difference';

  @override
  String get bgApartTip => 'Difference. A low value stays near this background. A high value goes further away.';

  @override
  String get bgAgain => 'New set';

  @override
  String get bgAgainTip => 'New set. Makes 18 new versions. Your background does not change.';

  @override
  String bgVariation(int n) {
    return 'Version $n';
  }

  @override
  String bgLayerOf(int n, int total) {
    return 'Layer $n of $total';
  }

  @override
  String bgFilterOf(int n, int total) {
    return 'Filter $n of $total';
  }

  @override
  String get bgHide => 'Hide';

  @override
  String get bgHideTip => 'Hide. The background does not show this part. Select again to show it.';

  @override
  String get bgShow => 'Show';

  @override
  String get bgUnhideTip => 'Show. The background shows this part again.';

  @override
  String get bgEarlier => 'Move left';

  @override
  String get bgEarlierTip => 'Move left. Puts this layer behind the one on its left.';

  @override
  String get bgEarlierFilterTip => 'Move left. This filter then works before the one on its left.';

  @override
  String get bgLater => 'Move right';

  @override
  String get bgLaterTip => 'Move right. Puts this layer in front of the one on its right.';

  @override
  String get bgLaterFilterTip => 'Move right. This filter then works after the one on its right.';

  @override
  String get bgCopy => 'Duplicate';

  @override
  String get bgCopyTip => 'Duplicate. Adds a copy next to this part. Ctrl+Z removes it.';

  @override
  String get bgShuffle => 'Random settings';

  @override
  String get bgShuffleTip => 'Random settings. Gives this part other settings at random. Ctrl+Z restores the old ones.';

  @override
  String get bgReset => 'Reset';

  @override
  String get bgResetTip => 'Reset. Gives this part its first settings again. Ctrl+Z restores your settings.';

  @override
  String get bgRemove => 'Remove';

  @override
  String get bgRemoveTip => 'Remove. Takes this part out of the background. Ctrl+Z restores it.';

  @override
  String get bgStyle => 'Style';

  @override
  String get bgMood => 'Mood';

  @override
  String bgMoodsAll(int n) {
    return 'All $n moods';
  }

  @override
  String get bgMoodsAllTip => 'All moods. Shows the moods for the other seasons too. The background does not change.';

  @override
  String get bgMoodsFewer => 'Show fewer';

  @override
  String get bgMoodsFewerTip =>
      'Show fewer. Shows only the moods that go with this object. The background does not change.';

  @override
  String get bgLighting => 'Light';

  @override
  String get bgShape => 'Shape';

  @override
  String get bgPlace => 'Position';

  @override
  String get bgMotion => 'Motion';

  @override
  String get bgLook => 'Look';

  @override
  String get bgSettings => 'Settings';

  @override
  String get bgPicture => 'Picture';

  @override
  String get bgPicturesHint => 'These are the pictures in your media library.';

  @override
  String get bgPicturesNone => 'Your media library has no pictures yet. Import one in Library, then return here.';

  @override
  String get bgLightFromTip => 'Light direction. The light comes from the left, from above or from the right.';

  @override
  String get bgLightBehindTip => 'Light from behind. A high value makes the object dark, with light around it.';

  @override
  String get bgFollowTip =>
      'Follow the colors. A low value keeps the colors of the object. A high value gives it the background colors.';

  @override
  String get bgFromLeft => 'Left';

  @override
  String get bgFromAbove => 'Above';

  @override
  String get bgFromRight => 'Right';

  @override
  String get bgSilhouette => 'Dark';

  @override
  String get bgArrange => 'New arrangement';

  @override
  String get bgArrangeTip =>
      'New arrangement. Puts the parts of this pattern in other places. The other settings stay.';

  @override
  String get bgPlaceCentre => 'Center';

  @override
  String get bgPlaceLeft => 'Left';

  @override
  String get bgPlaceRight => 'Right';

  @override
  String get bgPlaceLarge => 'Large';

  @override
  String get bgPlaceBelow => 'From below';

  @override
  String get bgPlaceAbove => 'Small, high';

  @override
  String get bgFlip => 'Mirror left and right';

  @override
  String get bgFlipTip => 'Mirror left and right. Turns the object around. Select again to restore it.';

  @override
  String get bgScale => 'Size';

  @override
  String get bgScaleTip => 'Size. The mouse wheel on the preview also changes it.';

  @override
  String get bgScalePattern => 'Pattern size';

  @override
  String get bgScalePatternTip =>
      'Pattern size. Makes the whole pattern larger or smaller. The mouse wheel on the preview also changes it.';

  @override
  String get bgTurn => 'Rotate';

  @override
  String get bgAcross => 'Left, right';

  @override
  String get bgUp => 'Up, down';

  @override
  String get bgDragTip => 'Position. You can also drag the preview.';

  @override
  String get bgLean => 'Lean back';

  @override
  String get bgLeanTip => 'Lean back. Puts the layer down like a floor.';

  @override
  String get bgTilt => 'Turn sideways';

  @override
  String get bgTiltTip => 'Turn sideways. Turns the layer like an open door.';

  @override
  String get bgRepeat => 'Number side by side';

  @override
  String get bgRepeatTip => 'Number side by side. Shows the layer more than one time in a row.';

  @override
  String get bgArea => 'Area';

  @override
  String get bgAreaTip => 'Area. The layer shows only in this part of the screen.';

  @override
  String get bgAreaAll => 'Full screen';

  @override
  String get bgAreaTop => 'Top';

  @override
  String get bgAreaBottom => 'Bottom';

  @override
  String get bgAreaEdge => 'Edges';

  @override
  String get bgAreaMiddle => 'Center';

  @override
  String get bgSpeed => 'Speed';

  @override
  String get bgSpeedTip => 'Speed. 0 stops the motion of this part.';

  @override
  String get bgWarp => 'Liquid effect';

  @override
  String get bgWarpTip => 'Liquid effect. Bends the pattern like water.';

  @override
  String get bgWarpSize => 'Size of the waves';

  @override
  String get bgWarpSizeTip => 'Size of the waves. Sets how large the liquid effect is.';

  @override
  String get bgLight => 'Brightness';

  @override
  String get bgContrast => 'Contrast';

  @override
  String get bgOpacity => 'Opacity';

  @override
  String get bgOpacityTip => 'Opacity. A low value lets the layers behind it show.';

  @override
  String get bgBlend => 'Mix with layers behind';

  @override
  String get bgBlendTip =>
      'Mix with layers behind. Sets how this layer goes over the ones behind it. Ctrl+Z restores the old choice.';

  @override
  String get bgBlendCover => 'Normal';

  @override
  String get bgBlendAdd => 'Add light';

  @override
  String get bgBlendScreen => 'Soft light';

  @override
  String get bgBlendDarken => 'Darken';

  @override
  String get bgBlendDifference => 'Color difference';

  @override
  String get bgBlendContrast => 'More contrast';

  @override
  String get bgShownIn => 'Shown in';

  @override
  String get bgShownInTip => 'Shown in. The layer shows only in this part of the song. Ctrl+Z restores the old choice.';

  @override
  String get bgWholeSong => 'Full song';

  @override
  String get bgSecond => 'Second color';

  @override
  String get bgSecondTip => 'Second color. Sets how much of the second color shows between the main colors.';

  @override
  String get bgOwn => 'Own colors for this layer';

  @override
  String get bgOwnTip =>
      'Own colors for this layer. The layer then keeps its colors when the background colors change.';

  @override
  String get bgToneGround => 'Base';

  @override
  String get bgToneDark => 'Dark';

  @override
  String get bgToneMain => 'Main';

  @override
  String get bgToneLight => 'Bright';

  @override
  String get bgToneSecond => 'Second';

  @override
  String get bgColoursOf => 'Background colors';

  @override
  String get bgPalette => 'Palettes';

  @override
  String get bgAdjust => 'Your own colors';

  @override
  String get bgHue => 'Shift colors';

  @override
  String get bgHueTip => 'Shift colors. Changes all colors together.';

  @override
  String get bgWholeOf => 'Whole background';

  @override
  String get bgSaturation => 'Color strength';

  @override
  String get bgSaturationTip => 'Color strength. 0 makes the background black and white.';

  @override
  String get bgWarmth => 'Warmth';

  @override
  String get bgWarmthTip => 'Warmth. Left is more blue. Right is more yellow.';

  @override
  String get bgGlow => 'Glow';

  @override
  String get bgGlowTip => 'Glow. Light goes out from the bright parts.';

  @override
  String get bgGlowSize => 'Size of the glow';

  @override
  String get bgEdge => 'Dark edges';

  @override
  String get bgGrain => 'Fine grain';

  @override
  String get bgGrainTip => 'Fine grain. Prevents bands in dark colors on an LED screen.';

  @override
  String get bgSpeedAll => 'Speed';

  @override
  String get bgSpeedAllTip => 'Speed. Makes the whole background faster or slower.';

  @override
  String get bgSongParts => 'Parts of the song';

  @override
  String get bgSongPartsHint => 'The background can grow in a chorus and a bridge.';

  @override
  String get bgRiseChorus => 'More in chorus';

  @override
  String get bgRiseBridge => 'More in bridge';

  @override
  String get bgRiseTip => 'More. Sets how much light, glow and speed increase in this part of the song.';

  @override
  String get bgChorusColour => 'Colors in chorus';

  @override
  String get bgChorusColourTip =>
      'Colors in chorus. The background slowly changes to these colors in a chorus. Ctrl+Z restores the old choice.';

  @override
  String get bgChorusSame => 'Same as verse';

  @override
  String get bgLyrics => 'Lyrics';

  @override
  String get bgProtect => 'Shade behind the lyrics';

  @override
  String get bgProtectTip => 'Shade behind the lyrics. Keeps white words easy to read on a bright pattern.';

  @override
  String get bgSliderReset => 'Double-click the line to set the first value again.';

  @override
  String get bgMoveItself => 'Moves by itself';

  @override
  String get bgMoveOnTip => 'Moves by itself. The value goes between two limits while the background runs.';

  @override
  String get bgMoveOffTip => 'Moves by itself. Select this to keep one value without motion.';

  @override
  String get bgMoveSwing => 'To and fro';

  @override
  String get bgMoveSwingTip => 'To and fro. The value goes to the limit and returns.';

  @override
  String get bgMoveRound => 'Full circle';

  @override
  String get bgMoveRoundTip => 'Full circle. The layer turns in one direction and does not stop.';

  @override
  String get bgMoveTo => 'To';

  @override
  String get bgMoveToTip => 'To. The other limit of the motion.';

  @override
  String get bgMoveTurn => 'One circle';

  @override
  String get bgMoveEvery => 'One cycle';

  @override
  String get bgMoveEveryTip => 'Time. Sets how long one full motion takes.';

  @override
  String get bgGone => 'Deleted background';

  @override
  String get bgStateLiveSaved => 'Saved and on screen.';

  @override
  String get bgInUse => 'In use now';

  @override
  String get bgUsedHere => 'uses this background';

  @override
  String get bgLeaveSave => 'Save and close';

  @override
  String get bgLeaveSaveTip => 'Save and close. Keeps this background in your library. Then the maker closes.';

  @override
  String bgRestored(String name) {
    return 'Restored: $name';
  }

  @override
  String get bgDeleteLive => 'This background is on a screen now. Show a different one, then delete it.';

  @override
  String get bgGoneNotice => 'This background is no longer in the library. The song uses the automatic one.';

  @override
  String get bgUseInSong => 'Use in a song';

  @override
  String get bgUseInSongTip =>
      'Use in a song. Choose a song in the open rundown. It then uses this background. Ctrl+Z restores the previous one.';

  @override
  String get bgFindSong => 'Find a song';

  @override
  String bgUsedIn(String name) {
    return 'Used in: $name';
  }

  @override
  String get bgTurnBlock => 'Rotation and repetition';

  @override
  String get bgMaker => 'Background maker';

  @override
  String get bgAutoTip =>
      'Automatic. The background follows the words of the song. Select another background to replace it.';

  @override
  String get bgFollowCardTip =>
      'Follow song card. This slide uses the background of the card. Select another background to replace it.';

  @override
  String get bgContentTip =>
      'Follow the content. Uses the background of the card or the slide. Select another background to replace it.';

  @override
  String get bgOffTip =>
      'No background. The words stay on an empty screen. Select another background to bring one back.';

  @override
  String get bgSolidTip =>
      'Color. Fills the screen with one color, which you set below this field. Select another background to replace it.';

  @override
  String get bgNoDefaultTip =>
      'None. The screen stays black while no background is on air. Select a background to fill it.';

  @override
  String get bgPickCard => 'Click a background to use it on this card. The other songs do not change.';

  @override
  String get bgStartOther => 'Start from another background';

  @override
  String get bgStartOtherTip =>
      'Start from another background. Opens the ready backgrounds below. Your work stays until you choose one.';

  @override
  String get bgStartShut => 'Close the list';

  @override
  String get bgStartShutTip => 'Close the list. Gives the preview more room. Your work stays.';

  @override
  String get bgLayerMore => 'More actions for this layer. Opens a menu to move, copy or reset it.';

  @override
  String get bgFilterMore => 'More actions for this filter. Opens a menu to move, copy or reset it.';

  @override
  String bgSeconds(int n) {
    return '$n s';
  }

  @override
  String get bgStateOnAir => 'On screen now';

  @override
  String get bgStateLive => 'Not saved. Saving changes the screen at once.';

  @override
  String get bgLeaveBodyLive =>
      'This background is on screen now. Saving changes the screen at once. Discarding loses your changes.';

  @override
  String bgFor(String name) {
    return 'Background · $name';
  }

  @override
  String get bgFindClear => 'Clear the search';

  @override
  String get bgFindClearTip => 'Clear the search. Shows everything again.';

  @override
  String get bgCategoryTip => 'Category. Shows only one group. The background does not change.';

  @override
  String bgDeleteUsedTitle(String name) {
    return 'Delete “$name”?';
  }

  @override
  String bgDeleteUsedBody(String names) {
    return 'Used in: $names. After this, the automatic background shows there. Ctrl+Z brings yours back.';
  }

  @override
  String get bgNone => 'Nothing matches. Try a shorter word.';

  @override
  String get bgBack => 'Back to backgrounds';

  @override
  String get bgFindName => 'Find a background';

  @override
  String get bgMoodWhole => 'Mood of the whole background';

  @override
  String get bgPickLive =>
      'Click a background to use it on this card. This card is on screen now: the new background shows from the next slide.';

  @override
  String bgSongChanged(String name) {
    return 'Background changed: $name';
  }

  @override
  String get bgSymbol => 'Symbol';

  @override
  String get bgHard => 'Lyrics are hard to read';

  @override
  String get bgClear => 'Make lyrics clear';

  @override
  String get bgClearTip =>
      'Make lyrics clear. Darkens the background behind the lyrics just enough. Ctrl+Z reverses this.';

  @override
  String get bgShadeTip =>
      'Shade behind the lyrics. A small value shows more of the picture. A large value makes the lyrics easier to read.';

  @override
  String get setLicense => 'Free software under the GNU GPL-3.0 licence.';

  @override
  String get setSourceCode => 'Open the source code on GitHub in the browser';

  @override
  String get songImport => 'Import songs';

  @override
  String get songImportTip =>
      'Import songs. Opens a window to add songs from other programs. Nothing changes until you choose a source.';

  @override
  String get songImportHint =>
      'Adds the songs of your other program to this library. Songs that you already have are skipped.';

  @override
  String get songImportLooking => 'Looking for songs on this computer…';

  @override
  String get songImportHere => 'Found on this computer';

  @override
  String songImportFrom(String name, num n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'Import $n songs from $name',
      one: 'Import 1 song from $name',
    );
    return '$_temp0';
  }

  @override
  String songImportFromTip(String name) {
    return 'Import from $name. Adds its songs to the library. The booth saves a backup first, and the screens do not change.';
  }

  @override
  String get songImportElsewhere => 'From another place';

  @override
  String get importFiles => 'Choose files';

  @override
  String get importFolder => 'Choose folder';

  @override
  String get songImportFilesTip =>
      'Choose files. Opens the file window of this computer, then adds the songs in your files. The booth saves a backup first, and the screens do not change.';

  @override
  String get songImportFolderTip =>
      'Choose folder. Opens the folder window of this computer, then adds all songs in that folder. The booth saves a backup first, and the screens do not change.';

  @override
  String songImporting(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n songs added so far…',
      one: '1 song added so far…',
      zero: 'Reading the songs…',
    );
    return '$_temp0';
  }

  @override
  String get songImportCanClose => 'You can close this window. The import continues, and the screens do not change.';

  @override
  String songImportDone(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n songs added to the library',
      one: '1 song added to the library',
    );
    return '$_temp0';
  }

  @override
  String get songImportNothing => 'No songs found';

  @override
  String get songImportNothingHint => 'Choose the file or folder where the other program keeps its songs.';

  @override
  String songImportAll(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'You already have all $n songs',
      one: 'You already have this song',
    );
    return '$_temp0';
  }

  @override
  String songImportAlready(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n songs were already in the library.',
      one: '1 song was already in the library.',
    );
    return '$_temp0';
  }

  @override
  String songImportUnread(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n files could not be read:',
      one: '1 file could not be read:',
    );
    return '$_temp0';
  }

  @override
  String get songImportBackup => 'The library from before the import is a backup in Settings > Import and backups.';

  @override
  String get songImportMore => 'Import more songs';

  @override
  String get songImportMoreTip =>
      'Import more songs. Shows the sources again. The songs you added stay in the library.';

  @override
  String get songImportStopped =>
      'The import stopped. The songs added so far stay in the library. Import again to add the rest.';

  @override
  String get setProPresenterReplaces => 'Replaces your whole library.';

  @override
  String get bibles => 'Bible translations';

  @override
  String biblesBuiltIn(String names) {
    return 'Included with the app: $names';
  }

  @override
  String get biblesNone => 'No translation yet. Add one to show Bible verses.';

  @override
  String get bibleAdd => 'Add translation';

  @override
  String get bibleAddTip =>
      'Add translation. Opens a window to add a Bible from a file. Nothing changes until you save.';

  @override
  String get bibleAddHint => 'Choose the file of a Bible that your church may use.';

  @override
  String get bibleFile => 'Choose file';

  @override
  String get bibleFileTip =>
      'Choose file. Opens the file window of this computer, then shows what the file contains. Nothing changes until you save.';

  @override
  String get bibleFolderTip =>
      'Choose folder. Opens the folder window of this computer, then shows which books the folder contains. Nothing changes until you save.';

  @override
  String get bibleReading => 'Reading the Bible…';

  @override
  String get bibleSaving => 'Saving the Bible…';

  @override
  String get bibleName => 'Name';

  @override
  String get bibleShort => 'Short name';

  @override
  String get bibleShortHint =>
      'Up to 12 letters and numbers, for example TB2. It can show after the reference on the screens.';

  @override
  String get bibleLanguage => 'Language';

  @override
  String get bibleOtherLanguage => 'Other language';

  @override
  String get bibleCopyright => 'Copyright';

  @override
  String bibleBooks(int n) {
    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: '$n books', one: '1 book');
    return '$_temp0';
  }

  @override
  String get bibleSaveTip =>
      'Add translation. Saves this Bible on the booth computer for your verses. The screens do not change.';

  @override
  String bibleReplaces(String name) {
    return '$name is already in your list. If you save, this file replaces it.';
  }

  @override
  String bibleExists(String name) {
    return '$name is taken. Choose another short name of up to 12 letters and numbers, for example TB2.';
  }

  @override
  String get bibleUnreadable =>
      'myPresenter cannot read a Bible from this. Choose an OSIS, Zefania, OpenSong, USFM or JSON file.';

  @override
  String get bibleNotSaved => 'The Bible is not saved. Try again.';

  @override
  String get bibleRemove => 'Remove translation';

  @override
  String bibleRemoveTip(String name) {
    return 'Remove $name. Asks first, then deletes this translation from the booth computer. Verses in your rundowns stay.';
  }

  @override
  String bibleRemoveTitle(String name) {
    return 'Remove $name?';
  }

  @override
  String get bibleRemoveBody =>
      'Verses that are already in your rundowns stay. To use this translation again, add its file again.';

  @override
  String get frLibSongs => 'Import songs from another program';

  @override
  String get frLibSongsBody =>
      'From OpenLP, EasyWorship, FreeShow, OpenSong, OpenLyrics or ChordPro. You import them in the last step.';

  @override
  String frLibSongsFound(String names) {
    return 'Found on this computer: $names. You import them in the last step.';
  }

  @override
  String get setMove => 'Move from another program';

  @override
  String get findSongImport =>
      'import songs openlp easyworship freeshow opensong openlyrics chordpro propresenter pro6 migrate other program';

  @override
  String get findBibleImport => 'import bible translation version osis zefania usfm verse';

  @override
  String songImportCount(int n) {
    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: '$n songs', one: '1 song');
    return '$_temp0';
  }

  @override
  String songImportTitles(String titles) {
    return '$titles and more';
  }

  @override
  String get songImportWhat => 'Where other programs keep their songs';

  @override
  String get songImportWhatOpenLP => 'The file songs.sqlite in %APPDATA%\\openlp\\data\\songs';

  @override
  String get songImportWhatEasyWorship => 'The folder Public Documents\\Softouch\\EasyWorship';

  @override
  String get songImportWhatFreeShow => 'The folder Documents\\FreeShow\\Shows';

  @override
  String get songImportWhatOpenSong => 'The folder Documents\\OpenSong\\Songs';

  @override
  String get songImportWhatProPresenter6 => 'The folder Documents\\ProPresenter6';

  @override
  String get songImportWhatProPresenter7 => 'The .pro files in Documents\\ProPresenter\\Libraries';

  @override
  String get songImportWhatFiles => 'The song files, or the folder with all of them';

  @override
  String songImportOf(int n, int all) {
    return '$n of $all songs';
  }

  @override
  String get songImportUnreadHelp =>
      'These files are damaged or contain no lyrics. Export the songs again from your other program, or paste the lyrics with Create song.';

  @override
  String get setMoveSongs => 'Songs from another program';

  @override
  String get setMoveSongsHint =>
      'Adds songs from OpenLP, EasyWorship, FreeShow, OpenSong, OpenLyrics and ChordPro. Your library stays.';

  @override
  String get bibleFormats =>
      'Files that end in .xml, .usfm, .sfm or .json work: OSIS, Zefania, OpenSong and USFM. If each book has its own file, choose the folder.';

  @override
  String bibleSomeBooks(int n) {
    return 'Only $n of 66 books';
  }

  @override
  String get bibleOther => 'Choose another file';

  @override
  String get bibleOtherTip =>
      'Choose another file. Returns to the first step, where you choose the file. Nothing is saved.';

  @override
  String get bibleNotRemoved => 'The translation is still there. Try again.';

  @override
  String songImportDoneUnread(int n, int files) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n songs added',
      one: '1 song added',
      zero: 'No songs added',
    );
    String _temp1 = intl.Intl.pluralLogic(
      files,
      locale: localeName,
      other: '$files files could not be read',
      one: '1 file could not be read',
    );
    return '$_temp0, $_temp1. Open Import songs again to see which.';
  }

  @override
  String songImportNoneNew(String name) {
    return '$name: all its songs are already in the library.';
  }

  @override
  String get setControllers => 'MIDI and OSC';

  @override
  String get findControllers =>
      'pedal foot switch pad keyboard controller remote program change note Ableton QLab TouchOSC';

  @override
  String get ctlMidi => 'MIDI';

  @override
  String get ctlLead =>
      'A MIDI pedal, pad or keyboard can change the slides. Connect it to this computer, then select it here.';

  @override
  String get ctlLooking => 'Looking for MIDI devices';

  @override
  String get ctlDevice => 'MIDI device';

  @override
  String get ctlDeviceTip =>
      'MIDI device. Selects the device that changes the slides. Select “None” to use no device. This choice does not change the screens.';

  @override
  String get ctlNoMidi => 'MIDI works on a booth computer with Windows or macOS.';

  @override
  String get ctlNoDevice => 'No MIDI device found. When you connect one, it appears here by itself.';

  @override
  String get ctlLost => 'This device is not connected. Check the cable. Its keys work again when you connect it.';

  @override
  String get ctlPress => 'Press a key on the MIDI device. It appears here.';

  @override
  String get ctlHeld =>
      'While this page is open, the MIDI device and OSC messages do not change the screens. Keyboard shortcuts still do.';

  @override
  String ctlNote(String n) {
    return 'Note $n';
  }

  @override
  String ctlProgram(String n) {
    return 'Program change $n';
  }

  @override
  String ctlControl(String n) {
    return 'Control $n';
  }

  @override
  String get ctlChoose => 'Choose what it does';

  @override
  String get ctlAction => 'What this key does';

  @override
  String get ctlActionTip =>
      'What this key does. Selects the action of this key. It works after you close this page. This choice does not change the screens.';

  @override
  String get ctlRemove => 'Remove this action';

  @override
  String get ctlRemoveTip =>
      'Remove this action. The key on the device then does nothing. Press it again to select a new action.';

  @override
  String get ctlNextCard => 'Next card';

  @override
  String get ctlPreviousCard => 'Previous card';

  @override
  String get ctlSlides => 'One key for each slide, from slide 1';

  @override
  String ctlSection(String name) {
    return 'Next $name';
  }

  @override
  String get ctlOsc => 'OSC';

  @override
  String get ctlOscLead =>
      'Other programs and tablets on the network can change the slides with OSC messages, for example QLab or TouchOSC. When this is on, every device on this network can change the screens.';

  @override
  String get ctlOscOn => 'Receive OSC messages';

  @override
  String get ctlOscPort => 'UDP port';

  @override
  String get ctlOscTaken =>
      'Another program on this computer uses this port. Choose another port here and in the program that sends.';

  @override
  String get ctlSustain => 'Sustain pedal (control 64)';

  @override
  String get ctlChorus => 'Chorus';

  @override
  String ctlSlide(String n) {
    return 'Slide $n';
  }

  @override
  String get ctlOscNone => 'None yet';

  @override
  String get ctlOscLast => 'Last message';

  @override
  String ctlOscUnknown(String text) {
    return 'myPresenter does not know the last message: $text';
  }

  @override
  String get ctlOscGuide => 'All OSC messages';

  @override
  String get ctlPick => 'Choose your device';

  @override
  String ctlNotes(String a, String b) {
    return 'Notes $a to $b';
  }

  @override
  String ctlPrograms(String a, String b) {
    return 'Program change $a to $b';
  }

  @override
  String get ctlOscAddress => 'Address of this computer';

  @override
  String get ctlOscNoNetwork => 'This computer is not on a network.';

  @override
  String get setMore => 'More connections';

  @override
  String get setCameras => 'Cameras';

  @override
  String get findCameras => 'camera video capture HDMI USB NDI webcam';

  @override
  String get camLead =>
      'Add a camera here. Then select a song card in Edit, select Background, and choose the camera in the group Cameras.';

  @override
  String get camAddTitle => 'Add a camera';

  @override
  String get camAdd => 'Add';

  @override
  String get camAddTip => 'Add. Puts this camera in the background library. The screens do not change.';

  @override
  String get camOnNetwork => 'On the network (NDI)';

  @override
  String get camOnComputer => 'Connected to this computer';

  @override
  String get camLooking => 'Looking for cameras';

  @override
  String get camNone =>
      'No camera found. Connect a camera or a capture device to this computer, or start an NDI source on the network. It appears here by itself.';

  @override
  String get camNoneHere =>
      'No camera found. Connect a camera or a capture device to this computer. It appears here by itself.';

  @override
  String get camNoMore => 'No other camera found. When you connect one, it appears here by itself.';

  @override
  String get camNoNdi =>
      'To use cameras on the network, install NDI Tools on this computer. Then close myPresenter and open it again.';

  @override
  String get camNameLabel => 'Name';

  @override
  String get camName => 'Name of the camera';

  @override
  String get camNameNeeded => 'Type a name of up to 80 characters.';

  @override
  String get camSource => 'Source';

  @override
  String get camSourceTip =>
      'Source. Chooses the camera or the NDI source for this name. The screens that show it change immediately.';

  @override
  String get camRemove => 'Remove camera';

  @override
  String get camRemoveTip =>
      'Remove camera. Removes it from the background library. Songs that use it show their automatic background. Add the same camera again to restore it.';

  @override
  String camRemoveLiveTitle(String name) {
    return 'Remove the camera $name?';
  }

  @override
  String get camRemoveLiveBody =>
      'This camera is behind the lyrics now. The lyrics stay. Songs with this camera show their automatic background. If you add the same camera again, these songs show it again.';

  @override
  String get camWaiting => 'Waiting for the picture';

  @override
  String get camNoPicture => 'No picture';

  @override
  String camShows(String size, String rate) {
    return 'Picture received · $size · $rate frames per second';
  }

  @override
  String get camCheckSource => 'No picture. Make sure that the NDI source runs on the network.';

  @override
  String get camCheckCable => 'No picture. Check the cable, and close other programs that use this camera.';

  @override
  String get camGone => 'Removed camera';

  @override
  String get camGoneNotice => 'This camera is no longer in Settings. The song uses the automatic background.';

  @override
  String get camMissingTip =>
      'No picture. The song shows its automatic background. Opens the page Cameras of Settings. The screens do not change.';

  @override
  String get camManage => 'Manage cameras';

  @override
  String get camManageTip =>
      'Manage cameras. Closes this window and opens the page Cameras of Settings. The screens do not change.';

  @override
  String camNamed(String name) {
    return 'Camera · $name';
  }

  @override
  String camFindSilent(String name) {
    return 'Camera without a picture · $name. The song shows its automatic background.';
  }

  @override
  String get camFindGone =>
      'The camera of this background is not in Settings. The song shows its automatic background.';

  @override
  String healthCamera(String name) {
    return 'No picture from $name';
  }

  @override
  String get healthCameraEffect =>
      'The screens keep the last picture of the camera, or show the automatic background of the song.';

  @override
  String get healthCameraSteps =>
      'Make sure that the camera is on.\nCheck its cable or its network.\nOpen Settings, Cameras to see the picture.';
}
