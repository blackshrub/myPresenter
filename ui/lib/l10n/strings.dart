import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'strings_en.dart';
import 'strings_id.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of S
/// returned by `S.of(context)`.
///
/// Applications need to include `S.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/strings.dart';
///
/// return MaterialApp(
///   localizationsDelegates: S.localizationsDelegates,
///   supportedLocales: S.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the S.supportedLocales
/// property.
abstract class S {
  S(String locale) : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static S of(BuildContext context) {
    return Localizations.of<S>(context, S)!;
  }

  static const LocalizationsDelegate<S> delegate = _SDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates = <LocalizationsDelegate<dynamic>>[
    delegate,
    ...GlobalMaterialLocalizations.delegates,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en'), Locale('id')];

  /// No description provided for @cueReturnStep.
  ///
  /// In en, this message translates to:
  /// **'Return to'**
  String get cueReturnStep;

  /// No description provided for @cuePlayVideo.
  ///
  /// In en, this message translates to:
  /// **'Start video'**
  String get cuePlayVideo;

  /// No description provided for @cueRestoreStep.
  ///
  /// In en, this message translates to:
  /// **'Show again'**
  String get cueRestoreStep;

  /// No description provided for @cueRestoreMusic.
  ///
  /// In en, this message translates to:
  /// **'Music continues'**
  String get cueRestoreMusic;

  /// No description provided for @cueMusicAgain.
  ///
  /// In en, this message translates to:
  /// **'Music starts again'**
  String get cueMusicAgain;

  /// No description provided for @runIfSkip.
  ///
  /// In en, this message translates to:
  /// **'Estimated end if skipped'**
  String get runIfSkip;

  /// No description provided for @runSimulate.
  ///
  /// In en, this message translates to:
  /// **'What if we skip a video?'**
  String get runSimulate;

  /// No description provided for @runSimulateOnly.
  ///
  /// In en, this message translates to:
  /// **'Estimate only. The rundown stays the same.'**
  String get runSimulateOnly;

  /// No description provided for @runWaitEstimate.
  ///
  /// In en, this message translates to:
  /// **'Add the missing durations to estimate the end.'**
  String get runWaitEstimate;

  /// No description provided for @signalPath.
  ///
  /// In en, this message translates to:
  /// **'Signal path'**
  String get signalPath;

  /// No description provided for @signalCapture.
  ///
  /// In en, this message translates to:
  /// **'Preview OBS Program'**
  String get signalCapture;

  /// No description provided for @signalNoPreview.
  ///
  /// In en, this message translates to:
  /// **'No preview. Check Program in OBS.'**
  String get signalNoPreview;

  /// No description provided for @signalLastPicture.
  ///
  /// In en, this message translates to:
  /// **'OBS Program snapshot'**
  String get signalLastPicture;

  /// No description provided for @signalStale.
  ///
  /// In en, this message translates to:
  /// **'Waiting for a current reading. Check the mixer connection.'**
  String get signalStale;

  /// No description provided for @signalSender.
  ///
  /// In en, this message translates to:
  /// **'NDI sent'**
  String get signalSender;

  /// No description provided for @signalSenderWait.
  ///
  /// In en, this message translates to:
  /// **'Waiting for an NDI frame'**
  String get signalSenderWait;

  /// No description provided for @signalSlow.
  ///
  /// In en, this message translates to:
  /// **'NDI is behind. Check the booth load.'**
  String get signalSlow;

  /// No description provided for @signalReceiver.
  ///
  /// In en, this message translates to:
  /// **'Receiver detected'**
  String get signalReceiver;

  /// No description provided for @signalReceiverWait.
  ///
  /// In en, this message translates to:
  /// **'No receiver detected. Check the source on the mixer.'**
  String get signalReceiverWait;

  /// No description provided for @signalSelect.
  ///
  /// In en, this message translates to:
  /// **'Check the input name and booth computer.'**
  String get signalSelect;

  /// No description provided for @signalUnknown.
  ///
  /// In en, this message translates to:
  /// **'Check the source in Program.'**
  String get signalUnknown;

  /// No description provided for @signalHidden.
  ///
  /// In en, this message translates to:
  /// **'Source hidden. Check the scene and parent groups.'**
  String get signalHidden;

  /// No description provided for @signalInvisible.
  ///
  /// In en, this message translates to:
  /// **'Check source opacity, scale and crop.'**
  String get signalInvisible;

  /// No description provided for @signalCamera.
  ///
  /// In en, this message translates to:
  /// **'Another source is on Program. Check the scene if you expect slides.'**
  String get signalCamera;

  /// No description provided for @signalInProgram.
  ///
  /// In en, this message translates to:
  /// **'Source in Program. Check the final picture.'**
  String get signalInProgram;

  /// No description provided for @signalAlpha.
  ///
  /// In en, this message translates to:
  /// **'A transparent preset needs alpha.'**
  String get signalAlpha;

  /// No description provided for @signalMuted.
  ///
  /// In en, this message translates to:
  /// **'Input muted'**
  String get signalMuted;

  /// No description provided for @signalAudio.
  ///
  /// In en, this message translates to:
  /// **'Input meter active'**
  String get signalAudio;

  /// No description provided for @signalAudioGap.
  ///
  /// In en, this message translates to:
  /// **'Audio interrupted at the sender'**
  String get signalAudioGap;

  /// No description provided for @signalAudioUnknown.
  ///
  /// In en, this message translates to:
  /// **'Check audio at the destination'**
  String get signalAudioUnknown;

  /// No description provided for @signalChecked.
  ///
  /// In en, this message translates to:
  /// **'Last reading'**
  String get signalChecked;

  /// No description provided for @signalStalled.
  ///
  /// In en, this message translates to:
  /// **'No recent NDI send. Check the output.'**
  String get signalStalled;

  /// No description provided for @signalTest.
  ///
  /// In en, this message translates to:
  /// **'Test NDI in Preview'**
  String get signalTest;

  /// No description provided for @signalTestHint.
  ///
  /// In en, this message translates to:
  /// **'Two numbered frames replace the picture in OBS Preview for up to two seconds.'**
  String get signalTestHint;

  /// No description provided for @signalVerified.
  ///
  /// In en, this message translates to:
  /// **'Both frames reached the OBS input'**
  String get signalVerified;

  /// No description provided for @signalFailed.
  ///
  /// In en, this message translates to:
  /// **'No match. Keep the input in OBS Preview and check the receiver.'**
  String get signalFailed;

  /// No description provided for @signalTesting.
  ///
  /// In en, this message translates to:
  /// **'Checking both frames…'**
  String get signalTesting;

  /// No description provided for @moveStart.
  ///
  /// In en, this message translates to:
  /// **'Restore or move from another computer'**
  String get moveStart;

  /// No description provided for @moveTitle.
  ///
  /// In en, this message translates to:
  /// **'Move to a new computer'**
  String get moveTitle;

  /// No description provided for @moveRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore this booth'**
  String get moveRestore;

  /// No description provided for @moveRoutine.
  ///
  /// In en, this message translates to:
  /// **'Routine cloud backup'**
  String get moveRoutine;

  /// No description provided for @moveBasic.
  ///
  /// In en, this message translates to:
  /// **'All text and settings, plus media for the selected service'**
  String get moveBasic;

  /// No description provided for @moveFull.
  ///
  /// In en, this message translates to:
  /// **'Full transfer'**
  String get moveFull;

  /// No description provided for @moveFullInfo.
  ///
  /// In en, this message translates to:
  /// **'Includes the entire media library. Stop editing on the old computer until the transfer finishes.'**
  String get moveFullInfo;

  /// No description provided for @moveLan.
  ///
  /// In en, this message translates to:
  /// **'Direct transfer over LAN'**
  String get moveLan;

  /// No description provided for @moveLanInfo.
  ///
  /// In en, this message translates to:
  /// **'Both computers on the same network'**
  String get moveLanInfo;

  /// No description provided for @moveCloud.
  ///
  /// In en, this message translates to:
  /// **'Cloud for 6 hours'**
  String get moveCloud;

  /// No description provided for @moveCloudInfo.
  ///
  /// In en, this message translates to:
  /// **'One copy, valid for 6 hours after upload'**
  String get moveCloudInfo;

  /// No description provided for @moveLocal.
  ///
  /// In en, this message translates to:
  /// **'Local folder or external drive'**
  String get moveLocal;

  /// No description provided for @moveLocalInfo.
  ///
  /// In en, this message translates to:
  /// **'Copy without an internet connection'**
  String get moveLocalInfo;

  /// No description provided for @moveText.
  ///
  /// In en, this message translates to:
  /// **'Restore text and settings only'**
  String get moveText;

  /// No description provided for @moveTextHint.
  ///
  /// In en, this message translates to:
  /// **'Use the latest text backup if the service media is unavailable or out of date.'**
  String get moveTextHint;

  /// No description provided for @moveScope.
  ///
  /// In en, this message translates to:
  /// **'The backup includes lyrics, liturgy, rundowns and settings. It copies media only for the selected service. Keep a separate copy of the other media.'**
  String get moveScope;

  /// No description provided for @moveReceiveLan.
  ///
  /// In en, this message translates to:
  /// **'On the old computer, open Settings, then Import and backups. Select Move to a new computer and start a LAN transfer. Enter the address and code shown there.'**
  String get moveReceiveLan;

  /// No description provided for @moveReceiveCloud.
  ///
  /// In en, this message translates to:
  /// **'Enter the recovery code from the old computer. If you lost it, ask the administrator.'**
  String get moveReceiveCloud;

  /// No description provided for @moveSendLan.
  ///
  /// In en, this message translates to:
  /// **'Start the transfer here. On the new computer, select Direct transfer over LAN during setup. Keep both computers on.'**
  String get moveSendLan;

  /// No description provided for @moveSendCloud.
  ///
  /// In en, this message translates to:
  /// **'On the new computer, select Cloud for 6 hours during setup. Enter the recovery code. Finish the download within 6 hours of the upload. Use LAN or an external drive for large libraries on slow connections.'**
  String get moveSendCloud;

  /// No description provided for @moveFolderOut.
  ///
  /// In en, this message translates to:
  /// **'Select a folder with enough free space. Keep the myPresenter-transfer folder and its contents together.'**
  String get moveFolderOut;

  /// No description provided for @moveFolderIn.
  ///
  /// In en, this message translates to:
  /// **'Select the folder that contains myPresenter-transfer on your drive.'**
  String get moveFolderIn;

  /// No description provided for @moveReview.
  ///
  /// In en, this message translates to:
  /// **'Library restored. Check displays, NDI and audio before you save. Outputs stay off until then.'**
  String get moveReview;

  /// No description provided for @moveConfirm.
  ///
  /// In en, this message translates to:
  /// **'After verification, this computer takes over cloud backup. The old computer keeps its local files.'**
  String get moveConfirm;

  /// No description provided for @moveCode.
  ///
  /// In en, this message translates to:
  /// **'Recovery code'**
  String get moveCode;

  /// No description provided for @moveAddress.
  ///
  /// In en, this message translates to:
  /// **'LAN address and code'**
  String get moveAddress;

  /// No description provided for @moveBooth.
  ///
  /// In en, this message translates to:
  /// **'Booth ID'**
  String get moveBooth;

  /// No description provided for @moveMachine.
  ///
  /// In en, this message translates to:
  /// **'Machine ID'**
  String get moveMachine;

  /// No description provided for @moveDetails.
  ///
  /// In en, this message translates to:
  /// **'Backup settings and recovery code'**
  String get moveDetails;

  /// No description provided for @moveActive.
  ///
  /// In en, this message translates to:
  /// **'Media to back up'**
  String get moveActive;

  /// No description provided for @moveAuto.
  ///
  /// In en, this message translates to:
  /// **'Automatic · Next service'**
  String get moveAuto;

  /// No description provided for @moveSync.
  ///
  /// In en, this message translates to:
  /// **'Cloud backup'**
  String get moveSync;

  /// No description provided for @moveSyncNow.
  ///
  /// In en, this message translates to:
  /// **'Sync now'**
  String get moveSyncNow;

  /// No description provided for @moveSaved.
  ///
  /// In en, this message translates to:
  /// **'Service media saved'**
  String get moveSaved;

  /// No description provided for @moveSavedText.
  ///
  /// In en, this message translates to:
  /// **'Text and settings saved'**
  String get moveSavedText;

  /// No description provided for @moveExpires.
  ///
  /// In en, this message translates to:
  /// **'Full copy available until'**
  String get moveExpires;

  /// No description provided for @movePreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing files'**
  String get movePreparing;

  /// No description provided for @moveUpload.
  ///
  /// In en, this message translates to:
  /// **'Uploading'**
  String get moveUpload;

  /// No description provided for @moveSend.
  ///
  /// In en, this message translates to:
  /// **'Sending files'**
  String get moveSend;

  /// No description provided for @moveCopy.
  ///
  /// In en, this message translates to:
  /// **'Copying files'**
  String get moveCopy;

  /// No description provided for @moveDownload.
  ///
  /// In en, this message translates to:
  /// **'Receiving files'**
  String get moveDownload;

  /// No description provided for @moveVerify.
  ///
  /// In en, this message translates to:
  /// **'Verifying the copy'**
  String get moveVerify;

  /// No description provided for @moveRetrying.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting automatically'**
  String get moveRetrying;

  /// No description provided for @moveCloudFull.
  ///
  /// In en, this message translates to:
  /// **'Insufficient cloud storage. Use LAN or an external drive.'**
  String get moveCloudFull;

  /// No description provided for @moveDiskFull.
  ///
  /// In en, this message translates to:
  /// **'Free space on the destination drive. Try again to resume the transfer.'**
  String get moveDiskFull;

  /// No description provided for @moveReady.
  ///
  /// In en, this message translates to:
  /// **'Files verified. Restart to check the outputs on this computer.'**
  String get moveReady;

  /// No description provided for @moveInstalled.
  ///
  /// In en, this message translates to:
  /// **'Restart myPresenter'**
  String get moveInstalled;

  /// No description provided for @moveBroadcast.
  ///
  /// In en, this message translates to:
  /// **'Media transfer paused during Live or while the broadcast connection is active or unavailable.'**
  String get moveBroadcast;

  /// No description provided for @movePaused.
  ///
  /// In en, this message translates to:
  /// **'Sync paused'**
  String get movePaused;

  /// No description provided for @moveResume.
  ///
  /// In en, this message translates to:
  /// **'Resume sync'**
  String get moveResume;

  /// No description provided for @movePair.
  ///
  /// In en, this message translates to:
  /// **'Enter this address and code on the new computer within 15 minutes.'**
  String get movePair;

  /// No description provided for @moveDone.
  ///
  /// In en, this message translates to:
  /// **'Transfer complete'**
  String get moveDone;

  /// No description provided for @moveSynced.
  ///
  /// In en, this message translates to:
  /// **'Up to date'**
  String get moveSynced;

  /// No description provided for @moveEmpty.
  ///
  /// In en, this message translates to:
  /// **'No upcoming service. Select a service to include its media.'**
  String get moveEmpty;

  /// No description provided for @moveCancelled.
  ///
  /// In en, this message translates to:
  /// **'Transfer cancelled'**
  String get moveCancelled;

  /// No description provided for @moveBadCode.
  ///
  /// In en, this message translates to:
  /// **'Check the recovery code. It may have changed after a transfer.'**
  String get moveBadCode;

  /// No description provided for @moveBadPair.
  ///
  /// In en, this message translates to:
  /// **'Check the address and code on the old computer.'**
  String get moveBadPair;

  /// No description provided for @moveUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This copy is unavailable or has expired.'**
  String get moveUnavailable;

  /// No description provided for @moveUnconfigured.
  ///
  /// In en, this message translates to:
  /// **'Cloud backup is not configured on this computer. LAN and local copies are available.'**
  String get moveUnconfigured;

  /// No description provided for @moveDenied.
  ///
  /// In en, this message translates to:
  /// **'This computer cannot sync this booth. Check the booth registration with your administrator.'**
  String get moveDenied;

  /// No description provided for @moveMissing.
  ///
  /// In en, this message translates to:
  /// **'Some media files are missing. Check the source files on this computer.'**
  String get moveMissing;

  /// No description provided for @moveSyncError.
  ///
  /// In en, this message translates to:
  /// **'Check the connection and free space. Then select Sync now.'**
  String get moveSyncError;

  /// No description provided for @moveError.
  ///
  /// In en, this message translates to:
  /// **'Transfer incomplete. Check the connection and free space. Try again to resume.'**
  String get moveError;

  /// No description provided for @moveNetwork.
  ///
  /// In en, this message translates to:
  /// **'Connect both computers to the same LAN and try again.'**
  String get moveNetwork;

  /// No description provided for @moveOccupied.
  ///
  /// In en, this message translates to:
  /// **'This folder already contains a transfer. Select a different folder.'**
  String get moveOccupied;

  /// No description provided for @moveFolderError.
  ///
  /// In en, this message translates to:
  /// **'Select an existing folder.'**
  String get moveFolderError;

  /// No description provided for @moveStopped.
  ///
  /// In en, this message translates to:
  /// **'Sync is not running. Reopen myPresenter to start it.'**
  String get moveStopped;

  /// No description provided for @moveLoginItems.
  ///
  /// In en, this message translates to:
  /// **'Check Login Items'**
  String get moveLoginItems;

  /// No description provided for @moveWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for sync'**
  String get moveWaiting;

  /// No description provided for @moveBegin.
  ///
  /// In en, this message translates to:
  /// **'Start transfer'**
  String get moveBegin;

  /// No description provided for @moveAccept.
  ///
  /// In en, this message translates to:
  /// **'Restore on this computer'**
  String get moveAccept;

  /// No description provided for @moveBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get moveBack;

  /// No description provided for @moveBrowse.
  ///
  /// In en, this message translates to:
  /// **'Browse'**
  String get moveBrowse;

  /// No description provided for @moveCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get moveCopied;

  /// No description provided for @moveExists.
  ///
  /// In en, this message translates to:
  /// **'A full copy is already available.'**
  String get moveExists;

  /// No description provided for @cueReconnect.
  ///
  /// In en, this message translates to:
  /// **'Check the screens after the booth reconnects'**
  String get cueReconnect;

  /// No description provided for @openCardInEdit.
  ///
  /// In en, this message translates to:
  /// **'Open in Edit'**
  String get openCardInEdit;

  /// No description provided for @findEmergency.
  ///
  /// In en, this message translates to:
  /// **'black screen blank screen no lyrics missing picture stuck emergency'**
  String get findEmergency;

  /// No description provided for @findAudio.
  ///
  /// In en, this message translates to:
  /// **'sound volume speaker audio output mixer'**
  String get findAudio;

  /// No description provided for @suggestedSegment.
  ///
  /// In en, this message translates to:
  /// **'Suggested'**
  String get suggestedSegment;

  /// No description provided for @libraryUsedHere.
  ///
  /// In en, this message translates to:
  /// **'Already used'**
  String get libraryUsedHere;

  /// No description provided for @deckClickSlide.
  ///
  /// In en, this message translates to:
  /// **'Select a slide to show it live'**
  String get deckClickSlide;

  /// No description provided for @deckClickTwice.
  ///
  /// In en, this message translates to:
  /// **'Select once to cue. Select again to go live.'**
  String get deckClickTwice;

  /// No description provided for @deckClickOnly.
  ///
  /// In en, this message translates to:
  /// **'Next segment'**
  String get deckClickOnly;

  /// No description provided for @deckEnd.
  ///
  /// In en, this message translates to:
  /// **'End of segment'**
  String get deckEnd;

  /// No description provided for @deckExcerpt.
  ///
  /// In en, this message translates to:
  /// **'Slides {start}–{end}'**
  String deckExcerpt(int start, int end);

  /// No description provided for @deckVideo.
  ///
  /// In en, this message translates to:
  /// **'Arrange slides & videos'**
  String get deckVideo;

  /// No description provided for @deckVideoImport.
  ///
  /// In en, this message translates to:
  /// **'Import video…'**
  String get deckVideoImport;

  /// No description provided for @deckVideoHint.
  ///
  /// In en, this message translates to:
  /// **'Drag a slide or video into place. Changes save automatically in this rundown.'**
  String get deckVideoHint;

  /// No description provided for @deckVideoAfter.
  ///
  /// In en, this message translates to:
  /// **'After slide {n}'**
  String deckVideoAfter(int n);

  /// No description provided for @deckVideoNext.
  ///
  /// In en, this message translates to:
  /// **'Continue automatically when the video ends'**
  String get deckVideoNext;

  /// No description provided for @deckVideoTarget.
  ///
  /// In en, this message translates to:
  /// **'Select a slide to insert the video after it.'**
  String get deckVideoTarget;

  /// No description provided for @deckVideoSearch.
  ///
  /// In en, this message translates to:
  /// **'Search videos'**
  String get deckVideoSearch;

  /// No description provided for @deckVideoEmpty.
  ///
  /// In en, this message translates to:
  /// **'No videos in Posters & videos.'**
  String get deckVideoEmpty;

  /// No description provided for @deckVideoFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not import this video. Check the file and try again.'**
  String get deckVideoFailed;

  /// No description provided for @deckVideoLive.
  ///
  /// In en, this message translates to:
  /// **'Select another cue before changing the order.'**
  String get deckVideoLive;

  /// No description provided for @slideOrder.
  ///
  /// In en, this message translates to:
  /// **'Arrange slides'**
  String get slideOrder;

  /// No description provided for @slideOrderHint.
  ///
  /// In en, this message translates to:
  /// **'Drag an image or use the arrows. Changes save immediately for all cards that use this presentation.'**
  String get slideOrderHint;

  /// No description provided for @slideOrderLive.
  ///
  /// In en, this message translates to:
  /// **'End the live presentation before you change the order.'**
  String get slideOrderLive;

  /// No description provided for @slideOrderRange.
  ///
  /// In en, this message translates to:
  /// **'This card uses a range of slides. Check the page range after you reorder the slides.'**
  String get slideOrderRange;

  /// No description provided for @slideOrderStale.
  ///
  /// In en, this message translates to:
  /// **'The presentation changed. Close and reopen this panel to see the latest order.'**
  String get slideOrderStale;

  /// No description provided for @slideInitialPosition.
  ///
  /// In en, this message translates to:
  /// **'Original position {n}'**
  String slideInitialPosition(String n);

  /// No description provided for @slideEarlier.
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get slideEarlier;

  /// No description provided for @slideLater.
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get slideLater;

  /// No description provided for @imageSlides.
  ///
  /// In en, this message translates to:
  /// **'Slides from images'**
  String get imageSlides;

  /// No description provided for @imagePick.
  ///
  /// In en, this message translates to:
  /// **'Choose images'**
  String get imagePick;

  /// No description provided for @imageSlidesHint.
  ///
  /// In en, this message translates to:
  /// **'Select PNG or JPG files. Each image becomes one slide.'**
  String get imageSlidesHint;

  /// No description provided for @imageFailed.
  ///
  /// In en, this message translates to:
  /// **'This image could not be read. Check the file before you save.'**
  String get imageFailed;

  /// No description provided for @imageDeckName.
  ///
  /// In en, this message translates to:
  /// **'Presentation title'**
  String get imageDeckName;

  /// No description provided for @imageDeckSave.
  ///
  /// In en, this message translates to:
  /// **'Create presentation'**
  String get imageDeckSave;

  /// No description provided for @imageDeckSaved.
  ///
  /// In en, this message translates to:
  /// **'Presentation saved in the library.'**
  String get imageDeckSaved;

  /// No description provided for @deckStepName.
  ///
  /// In en, this message translates to:
  /// **'Step'**
  String get deckStepName;

  /// No description provided for @canvaImport.
  ///
  /// In en, this message translates to:
  /// **'Import from Canva'**
  String get canvaImport;

  /// No description provided for @canvaSyncing.
  ///
  /// In en, this message translates to:
  /// **'Syncing'**
  String get canvaSyncing;

  /// No description provided for @canvaWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the connection. myPresenter will retry automatically.'**
  String get canvaWaiting;

  /// No description provided for @canvaSyncNow.
  ///
  /// In en, this message translates to:
  /// **'Update from Canva'**
  String get canvaSyncNow;

  /// No description provided for @canvaAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto-update is on, including during Live.'**
  String get canvaAuto;

  /// No description provided for @canvaChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking Canva for changes…'**
  String get canvaChecking;

  /// No description provided for @canvaChecked.
  ///
  /// In en, this message translates to:
  /// **'Up to date · {time}'**
  String canvaChecked(String time);

  /// No description provided for @canvaUpdated.
  ///
  /// In en, this message translates to:
  /// **'Update applied · {time}'**
  String canvaUpdated(String time);

  /// No description provided for @canvaRetry.
  ///
  /// In en, this message translates to:
  /// **'Could not check Canva. The last copy is still available.'**
  String get canvaRetry;

  /// No description provided for @canvaNoLink.
  ///
  /// In en, this message translates to:
  /// **'This copy has no saved link. Import it from Canva again.'**
  String get canvaNoLink;

  /// No description provided for @presentationActions.
  ///
  /// In en, this message translates to:
  /// **'Presentation actions'**
  String get presentationActions;

  /// No description provided for @canvaAddress.
  ///
  /// In en, this message translates to:
  /// **'Speaker remote'**
  String get canvaAddress;

  /// No description provided for @phoneShow.
  ///
  /// In en, this message translates to:
  /// **'Show QR code and link'**
  String get phoneShow;

  /// No description provided for @phoneHide.
  ///
  /// In en, this message translates to:
  /// **'Hide QR code'**
  String get phoneHide;

  /// No description provided for @phoneStable.
  ///
  /// In en, this message translates to:
  /// **'This link stays with this presentation. Anyone with the link can change slides while it is live.'**
  String get phoneStable;

  /// No description provided for @phoneShort.
  ///
  /// In en, this message translates to:
  /// **'Scan the QR code or type this address within 2 minutes.'**
  String get phoneShort;

  /// No description provided for @phoneCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy link'**
  String get phoneCopy;

  /// No description provided for @phoneCopied.
  ///
  /// In en, this message translates to:
  /// **'Link copied'**
  String get phoneCopied;

  /// No description provided for @phoneCopyFailed.
  ///
  /// In en, this message translates to:
  /// **'Copy the address above.'**
  String get phoneCopyFailed;

  /// No description provided for @phoneLocalOnly.
  ///
  /// In en, this message translates to:
  /// **'Use local network'**
  String get phoneLocalOnly;

  /// No description provided for @phonePending.
  ///
  /// In en, this message translates to:
  /// **'Link unavailable. Check Booth access and the internet connection.'**
  String get phonePending;

  /// No description provided for @phoneTry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get phoneTry;

  /// No description provided for @canvaAnimation.
  ///
  /// In en, this message translates to:
  /// **'Animation'**
  String get canvaAnimation;

  /// No description provided for @canvaSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved at the booth'**
  String get canvaSaved;

  /// No description provided for @canvaLink.
  ///
  /// In en, this message translates to:
  /// **'Public view link'**
  String get canvaLink;

  /// No description provided for @canvaHint.
  ///
  /// In en, this message translates to:
  /// **'In Canva, select Share → Public view link → Copy link. You cannot use an “Anyone with the link” collaboration link.'**
  String get canvaHint;

  /// No description provided for @canvaPrepare.
  ///
  /// In en, this message translates to:
  /// **'Prepare slides'**
  String get canvaPrepare;

  /// No description provided for @canvaQueued.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the booth'**
  String get canvaQueued;

  /// No description provided for @canvaValidating.
  ///
  /// In en, this message translates to:
  /// **'Checking the public link'**
  String get canvaValidating;

  /// No description provided for @canvaOpening.
  ///
  /// In en, this message translates to:
  /// **'Opening the presentation'**
  String get canvaOpening;

  /// No description provided for @canvaSavingSlides.
  ///
  /// In en, this message translates to:
  /// **'Saving slides'**
  String get canvaSavingSlides;

  /// No description provided for @canvaSavingMedia.
  ///
  /// In en, this message translates to:
  /// **'Recording media'**
  String get canvaSavingMedia;

  /// No description provided for @canvaFinishing.
  ///
  /// In en, this message translates to:
  /// **'Checking the opening slide'**
  String get canvaFinishing;

  /// No description provided for @canvaSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving to the library'**
  String get canvaSaving;

  /// No description provided for @canvaElapsed.
  ///
  /// In en, this message translates to:
  /// **'Elapsed {time}'**
  String canvaElapsed(String time);

  /// No description provided for @canvaStepsSaved.
  ///
  /// In en, this message translates to:
  /// **'{count} steps saved'**
  String canvaStepsSaved(int count);

  /// No description provided for @canvaLastUpdate.
  ///
  /// In en, this message translates to:
  /// **'Last booth update {seconds} s ago.'**
  String canvaLastUpdate(int seconds);

  /// No description provided for @canvaBackground.
  ///
  /// In en, this message translates to:
  /// **'Continue in background'**
  String get canvaBackground;

  /// No description provided for @canvaReopen.
  ///
  /// In en, this message translates to:
  /// **'Select Canva again to see progress or the result.'**
  String get canvaReopen;

  /// No description provided for @canvaComplete.
  ///
  /// In en, this message translates to:
  /// **'Canva ready'**
  String get canvaComplete;

  /// No description provided for @canvaFailed.
  ///
  /// In en, this message translates to:
  /// **'Check Canva'**
  String get canvaFailed;

  /// No description provided for @canvaUnavailable.
  ///
  /// In en, this message translates to:
  /// **'No confirmation from the booth. Check your connection and the library before you retry.'**
  String get canvaUnavailable;

  /// No description provided for @canvaFirstStill.
  ///
  /// In en, this message translates to:
  /// **'Slide 1 will use the saved image. The booth could not verify its animation or audio.'**
  String get canvaFirstStill;

  /// No description provided for @canvaLinkError.
  ///
  /// In en, this message translates to:
  /// **'Use a Canva public view link. Select Share → Public view link → Copy link.'**
  String get canvaLinkError;

  /// No description provided for @canvaBrowserError.
  ///
  /// In en, this message translates to:
  /// **'Check that Chrome or Edge can start on the booth computer. Try again.'**
  String get canvaBrowserError;

  /// No description provided for @canvaStorageError.
  ///
  /// In en, this message translates to:
  /// **'Check free space on the booth computer. Try again.'**
  String get canvaStorageError;

  /// No description provided for @canvaLimitError.
  ///
  /// In en, this message translates to:
  /// **'The presentation is too large or took too long to prepare. Split it into shorter presentations.'**
  String get canvaLimitError;

  /// No description provided for @canvaViewerError.
  ///
  /// In en, this message translates to:
  /// **'Could not verify all slides. Check the Internet connection and public link. For video or unsupported content, use a separate media card or a PDF.'**
  String get canvaViewerError;

  /// No description provided for @canvaSummary.
  ///
  /// In en, this message translates to:
  /// **'{pages} slides · {clips} motion clips'**
  String canvaSummary(int pages, int clips);

  /// No description provided for @canvaResult.
  ///
  /// In en, this message translates to:
  /// **'{pages} pages · {steps} steps · {clips} motion clips'**
  String canvaResult(int pages, int steps, int clips);

  /// No description provided for @canvaReview.
  ///
  /// In en, this message translates to:
  /// **'Steps {steps} use still images. Check their motion and audio.'**
  String canvaReview(String steps);

  /// No description provided for @canvaStatic.
  ///
  /// In en, this message translates to:
  /// **'No motion was detected in the public view. Slides use the booth transition.'**
  String get canvaStatic;

  /// No description provided for @canvaReady.
  ///
  /// In en, this message translates to:
  /// **'You can present offline.'**
  String get canvaReady;

  /// No description provided for @phonePair.
  ///
  /// In en, this message translates to:
  /// **'Pair phone or tablet'**
  String get phonePair;

  /// No description provided for @phoneStop.
  ///
  /// In en, this message translates to:
  /// **'Disconnect phone'**
  String get phoneStop;

  /// No description provided for @phoneActive.
  ///
  /// In en, this message translates to:
  /// **'Phone connected'**
  String get phoneActive;

  /// No description provided for @phoneScan.
  ///
  /// In en, this message translates to:
  /// **'Use the same trusted network as the booth. Scan within 2 minutes.'**
  String get phoneScan;

  /// No description provided for @phoneProblem.
  ///
  /// In en, this message translates to:
  /// **'Check the booth network. Pair the phone again.'**
  String get phoneProblem;

  /// No description provided for @phoneExpired.
  ///
  /// In en, this message translates to:
  /// **'The code expired. Pair the phone again.'**
  String get phoneExpired;

  /// No description provided for @phoneQr.
  ///
  /// In en, this message translates to:
  /// **'QR code for this presentation'**
  String get phoneQr;

  /// No description provided for @deckRemote.
  ///
  /// In en, this message translates to:
  /// **'Slide remote'**
  String get deckRemote;

  /// No description provided for @deckEnable.
  ///
  /// In en, this message translates to:
  /// **'Enable slide remote'**
  String get deckEnable;

  /// No description provided for @deckStop.
  ///
  /// In en, this message translates to:
  /// **'Disable slide remote'**
  String get deckStop;

  /// No description provided for @deckRemoteCheck.
  ///
  /// In en, this message translates to:
  /// **'Test each button. The slide stays on air.'**
  String get deckRemoteCheck;

  /// No description provided for @deckScope.
  ///
  /// In en, this message translates to:
  /// **'Works in Live and Edit until you leave this card'**
  String get deckScope;

  /// No description provided for @deckUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Use a remote with Page Up and Page Down. Test both buttons again.'**
  String get deckUnsupported;

  /// No description provided for @deckPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous slide'**
  String get deckPrevious;

  /// No description provided for @deckNext.
  ///
  /// In en, this message translates to:
  /// **'Next slide'**
  String get deckNext;

  /// No description provided for @deckReceived.
  ///
  /// In en, this message translates to:
  /// **'Detected'**
  String get deckReceived;

  /// No description provided for @deckRemoteFirst.
  ///
  /// In en, this message translates to:
  /// **'First slide. Use Page Down.'**
  String get deckRemoteFirst;

  /// No description provided for @deckRemoteLast.
  ///
  /// In en, this message translates to:
  /// **'Last slide. Use Page Up.'**
  String get deckRemoteLast;

  /// No description provided for @deckRemoteOff.
  ///
  /// In en, this message translates to:
  /// **'Select Slide remote to enable Page Up and Page Down'**
  String get deckRemoteOff;

  /// No description provided for @deckRemoteSingle.
  ///
  /// In en, this message translates to:
  /// **'This card has one slide. Use the remote with a presentation that has at least two slides.'**
  String get deckRemoteSingle;

  /// No description provided for @deckRemoteIdle.
  ///
  /// In en, this message translates to:
  /// **'Page keys work on live presentations with manual playback. Use ← or → for the rundown.'**
  String get deckRemoteIdle;

  /// No description provided for @deckRemoteUpdate.
  ///
  /// In en, this message translates to:
  /// **'Update the booth to use a slide remote. Use ← or → for the rundown.'**
  String get deckRemoteUpdate;

  /// No description provided for @deckRemoteUnconfirmed.
  ///
  /// In en, this message translates to:
  /// **'Remote stopped. Check the slide on air.'**
  String get deckRemoteUnconfirmed;

  /// No description provided for @deckRemoteActive.
  ///
  /// In en, this message translates to:
  /// **'Remote on'**
  String get deckRemoteActive;

  /// No description provided for @monitorLastCue.
  ///
  /// In en, this message translates to:
  /// **'Last known cue'**
  String get monitorLastCue;

  /// No description provided for @monitorFromBooth.
  ///
  /// In en, this message translates to:
  /// **'Booth output'**
  String get monitorFromBooth;

  /// No description provided for @undoSpelling.
  ///
  /// In en, this message translates to:
  /// **'Undo correction'**
  String get undoSpelling;

  /// No description provided for @draftStorageUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Draft recovery unavailable. Save before leaving.'**
  String get draftStorageUnavailable;

  /// No description provided for @draftRecoverTitle.
  ///
  /// In en, this message translates to:
  /// **'Open your unsaved lyrics?'**
  String get draftRecoverTitle;

  /// No description provided for @draftSongTitle.
  ///
  /// In en, this message translates to:
  /// **'Open your song draft?'**
  String get draftSongTitle;

  /// No description provided for @draftSongBody.
  ///
  /// In en, this message translates to:
  /// **'Your draft has the title “{title}”. Open a separate copy to keep the booth version unchanged.'**
  String draftSongBody(String title);

  /// No description provided for @draftRecoverBody.
  ///
  /// In en, this message translates to:
  /// **'The booth has different lyrics. Open your text as a separate draft to compare the two versions.'**
  String get draftRecoverBody;

  /// No description provided for @draftKeepSaved.
  ///
  /// In en, this message translates to:
  /// **'Keep booth version'**
  String get draftKeepSaved;

  /// No description provided for @draftOpenCopy.
  ///
  /// In en, this message translates to:
  /// **'Open draft'**
  String get draftOpenCopy;

  /// No description provided for @draftRestored.
  ///
  /// In en, this message translates to:
  /// **'Draft restored on this device'**
  String get draftRestored;

  /// No description provided for @draftUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The original changed. Check the saved version.'**
  String get draftUnavailable;

  /// No description provided for @editUndoRemove.
  ///
  /// In en, this message translates to:
  /// **'Restore removed card'**
  String get editUndoRemove;

  /// No description provided for @editUndoDisplay.
  ///
  /// In en, this message translates to:
  /// **'Undo display change'**
  String get editUndoDisplay;

  /// No description provided for @editUndoClear.
  ///
  /// In en, this message translates to:
  /// **'Restore previous output'**
  String get editUndoClear;

  /// No description provided for @editUndoClearAll.
  ///
  /// In en, this message translates to:
  /// **'Restore everything that Clear all removed: slide, background, music, Stage message, timer and graphics'**
  String get editUndoClearAll;

  /// No description provided for @editUndoTimer.
  ///
  /// In en, this message translates to:
  /// **'Undo timer reset'**
  String get editUndoTimer;

  /// No description provided for @webControlBrief.
  ///
  /// In en, this message translates to:
  /// **'Web control'**
  String get webControlBrief;

  /// No description provided for @show.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get show;

  /// No description provided for @plan.
  ///
  /// In en, this message translates to:
  /// **'Plan'**
  String get plan;

  /// No description provided for @edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get edit;

  /// No description provided for @screens.
  ///
  /// In en, this message translates to:
  /// **'Screens'**
  String get screens;

  /// No description provided for @search.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get search;

  /// No description provided for @clearSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get clearSearch;

  /// No description provided for @playlist.
  ///
  /// In en, this message translates to:
  /// **'Rundown'**
  String get playlist;

  /// No description provided for @live.
  ///
  /// In en, this message translates to:
  /// **'Live'**
  String get live;

  /// No description provided for @next.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get next;

  /// No description provided for @cleared.
  ///
  /// In en, this message translates to:
  /// **'Cleared'**
  String get cleared;

  /// No description provided for @slides.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 slide} other{{n} slides}}'**
  String slides(int n);

  /// No description provided for @slideOf.
  ///
  /// In en, this message translates to:
  /// **'Slide {a} of {b}'**
  String slideOf(int a, int b);

  /// No description provided for @emptySlide.
  ///
  /// In en, this message translates to:
  /// **'Empty slide'**
  String get emptySlide;

  /// No description provided for @pictureSlide.
  ///
  /// In en, this message translates to:
  /// **'Picture slide'**
  String get pictureSlide;

  /// No description provided for @look.
  ///
  /// In en, this message translates to:
  /// **'All outputs except Stage'**
  String get look;

  /// No description provided for @stage.
  ///
  /// In en, this message translates to:
  /// **'Stage'**
  String get stage;

  /// No description provided for @message.
  ///
  /// In en, this message translates to:
  /// **'Message to Stage'**
  String get message;

  /// No description provided for @messageShort.
  ///
  /// In en, this message translates to:
  /// **'Message'**
  String get messageShort;

  /// No description provided for @props.
  ///
  /// In en, this message translates to:
  /// **'Graphics'**
  String get props;

  /// No description provided for @timers.
  ///
  /// In en, this message translates to:
  /// **'Timers'**
  String get timers;

  /// No description provided for @msgHint.
  ///
  /// In en, this message translates to:
  /// **'Type a Stage message'**
  String get msgHint;

  /// No description provided for @showMsg.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get showMsg;

  /// No description provided for @hideMsg.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get hideMsg;

  /// No description provided for @msgOn.
  ///
  /// In en, this message translates to:
  /// **'On Stage · “{m}”'**
  String msgOn(String m);

  /// No description provided for @msgOff.
  ///
  /// In en, this message translates to:
  /// **'No message on Stage'**
  String get msgOff;

  /// No description provided for @noReceiver.
  ///
  /// In en, this message translates to:
  /// **'Not connected to a screen'**
  String get noReceiver;

  /// No description provided for @receivers.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 receiver} other{{n} receivers}}'**
  String receivers(int n);

  /// No description provided for @vmixPgm.
  ///
  /// In en, this message translates to:
  /// **'vMix PGM'**
  String get vmixPgm;

  /// No description provided for @vmixPvw.
  ///
  /// In en, this message translates to:
  /// **'vMix PVW'**
  String get vmixPvw;

  /// No description provided for @otherOutputs.
  ///
  /// In en, this message translates to:
  /// **'Other outputs'**
  String get otherOutputs;

  /// No description provided for @audio.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get audio;

  /// No description provided for @stop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get stop;

  /// No description provided for @play.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get play;

  /// No description provided for @nextTrack.
  ///
  /// In en, this message translates to:
  /// **'Next track'**
  String get nextTrack;

  /// No description provided for @noSound.
  ///
  /// In en, this message translates to:
  /// **'No audio on air'**
  String get noSound;

  /// No description provided for @audioPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Audio tracks'**
  String get audioPlaylist;

  /// No description provided for @clearTitle.
  ///
  /// In en, this message translates to:
  /// **'Clear layers'**
  String get clearTitle;

  /// No description provided for @clearAll.
  ///
  /// In en, this message translates to:
  /// **'Clear all'**
  String get clearAll;

  /// No description provided for @endLive.
  ///
  /// In en, this message translates to:
  /// **'End Live'**
  String get endLive;

  /// No description provided for @resetRunBody.
  ///
  /// In en, this message translates to:
  /// **'This resets progress and timers and restores skipped cards.'**
  String get resetRunBody;

  /// No description provided for @endLiveTitle.
  ///
  /// In en, this message translates to:
  /// **'End this live session?'**
  String get endLiveTitle;

  /// No description provided for @endLiveBody.
  ///
  /// In en, this message translates to:
  /// **'The screens will clear. Audio and the Stage timer will stop. Speakers can upload files again. Rundown progress stays saved.'**
  String get endLiveBody;

  /// No description provided for @endLiveTip.
  ///
  /// In en, this message translates to:
  /// **'Stop the show and keep rundown progress'**
  String get endLiveTip;

  /// No description provided for @endLiveChanged.
  ///
  /// In en, this message translates to:
  /// **'The live position changed. Check the current card before you end Live.'**
  String get endLiveChanged;

  /// No description provided for @clearAllEffect.
  ///
  /// In en, this message translates to:
  /// **'Stops music and the Stage timer. The session stays live.'**
  String get clearAllEffect;

  /// No description provided for @liveDuration.
  ///
  /// In en, this message translates to:
  /// **'Live duration'**
  String get liveDuration;

  /// No description provided for @clearMedia.
  ///
  /// In en, this message translates to:
  /// **'Background'**
  String get clearMedia;

  /// No description provided for @clearProps.
  ///
  /// In en, this message translates to:
  /// **'Graphics'**
  String get clearProps;

  /// No description provided for @clearAudio.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get clearAudio;

  /// No description provided for @clearMsg.
  ///
  /// In en, this message translates to:
  /// **'Stage message'**
  String get clearMsg;

  /// No description provided for @clearSlideFull.
  ///
  /// In en, this message translates to:
  /// **'Clear slide'**
  String get clearSlideFull;

  /// No description provided for @clearMediaFull.
  ///
  /// In en, this message translates to:
  /// **'Clear background'**
  String get clearMediaFull;

  /// No description provided for @clearPropsFull.
  ///
  /// In en, this message translates to:
  /// **'Clear graphics'**
  String get clearPropsFull;

  /// No description provided for @clearAudioFull.
  ///
  /// In en, this message translates to:
  /// **'Clear audio'**
  String get clearAudioFull;

  /// No description provided for @clearMsgFull.
  ///
  /// In en, this message translates to:
  /// **'Clear Stage message'**
  String get clearMsgFull;

  /// No description provided for @clearMore.
  ///
  /// In en, this message translates to:
  /// **'More screen controls'**
  String get clearMore;

  /// No description provided for @start.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get start;

  /// No description provided for @pause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get pause;

  /// No description provided for @reset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get reset;

  /// No description provided for @over.
  ///
  /// In en, this message translates to:
  /// **'{t} over'**
  String over(String t);

  /// No description provided for @nextBox.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get nextBox;

  /// No description provided for @endOfPlaylist.
  ///
  /// In en, this message translates to:
  /// **'End of rundown'**
  String get endOfPlaylist;

  /// No description provided for @keysShow.
  ///
  /// In en, this message translates to:
  /// **'Space · Next slide'**
  String get keysShow;

  /// No description provided for @keysType.
  ///
  /// In en, this message translates to:
  /// **'Typing in {field} · Esc to exit'**
  String keysType(String field);

  /// No description provided for @coreMs.
  ///
  /// In en, this message translates to:
  /// **'Core {ms} ms'**
  String coreMs(int ms);

  /// No description provided for @coreOk.
  ///
  /// In en, this message translates to:
  /// **'Core connected'**
  String get coreOk;

  /// No description provided for @coreSlow.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the core…'**
  String get coreSlow;

  /// No description provided for @coreLost.
  ///
  /// In en, this message translates to:
  /// **'Core not answering'**
  String get coreLost;

  /// No description provided for @boothAccess.
  ///
  /// In en, this message translates to:
  /// **'Booth access'**
  String get boothAccess;

  /// No description provided for @boothLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading booth access…'**
  String get boothLoading;

  /// No description provided for @boothAccessFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not confirm booth access. Try again.'**
  String get boothAccessFailed;

  /// No description provided for @boothName.
  ///
  /// In en, this message translates to:
  /// **'Booth name'**
  String get boothName;

  /// No description provided for @boothNameCheck.
  ///
  /// In en, this message translates to:
  /// **'Use 1–80 characters'**
  String get boothNameCheck;

  /// No description provided for @boothOff.
  ///
  /// In en, this message translates to:
  /// **'Access is off. Remote sessions are closed.'**
  String get boothOff;

  /// No description provided for @boothOnline.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get boothOnline;

  /// No description provided for @boothWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the gateway'**
  String get boothWaiting;

  /// No description provided for @boothIdCopied.
  ///
  /// In en, this message translates to:
  /// **'ID copied'**
  String get boothIdCopied;

  /// No description provided for @boothDevices.
  ///
  /// In en, this message translates to:
  /// **'Registered devices'**
  String get boothDevices;

  /// No description provided for @boothNoDevices.
  ///
  /// In en, this message translates to:
  /// **'No devices have access to this booth yet.'**
  String get boothNoDevices;

  /// No description provided for @boothDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get boothDisconnect;

  /// No description provided for @boothDisconnectDevice.
  ///
  /// In en, this message translates to:
  /// **'Disconnect {device}'**
  String boothDisconnectDevice(String device);

  /// No description provided for @boothDisconnectTitle.
  ///
  /// In en, this message translates to:
  /// **'Disconnect this device?'**
  String get boothDisconnectTitle;

  /// No description provided for @boothDisconnectBody.
  ///
  /// In en, this message translates to:
  /// **'{device} will lose access to this booth. Other devices stay connected. The screens do not change.'**
  String boothDisconnectBody(String device);

  /// No description provided for @boothDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Device disconnected'**
  String get boothDisconnected;

  /// No description provided for @boothDisconnectFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not confirm the disconnection. Check the device list.'**
  String get boothDisconnectFailed;

  /// No description provided for @boothHistory.
  ///
  /// In en, this message translates to:
  /// **'Access history'**
  String get boothHistory;

  /// No description provided for @boothNoHistory.
  ///
  /// In en, this message translates to:
  /// **'No remote access yet'**
  String get boothNoHistory;

  /// No description provided for @boothLocation.
  ///
  /// In en, this message translates to:
  /// **'Approximate location: {location}'**
  String boothLocation(String location);

  /// No description provided for @boothUnknownLocation.
  ///
  /// In en, this message translates to:
  /// **'Location unavailable'**
  String get boothUnknownLocation;

  /// No description provided for @boothMoreHistory.
  ///
  /// In en, this message translates to:
  /// **'Show all sessions'**
  String get boothMoreHistory;

  /// No description provided for @boothLessHistory.
  ///
  /// In en, this message translates to:
  /// **'Show recent sessions'**
  String get boothLessHistory;

  /// No description provided for @boothLocalApi.
  ///
  /// In en, this message translates to:
  /// **'Local API'**
  String get boothLocalApi;

  /// No description provided for @boothMonitor.
  ///
  /// In en, this message translates to:
  /// **'Monitoring'**
  String get boothMonitor;

  /// No description provided for @webAccessTitle.
  ///
  /// In en, this message translates to:
  /// **'Connect to a booth'**
  String get webAccessTitle;

  /// No description provided for @webAccessHint.
  ///
  /// In en, this message translates to:
  /// **'Find both codes in Settings > Booth access on the booth computer'**
  String get webAccessHint;

  /// No description provided for @webAccessId.
  ///
  /// In en, this message translates to:
  /// **'Access ID'**
  String get webAccessId;

  /// No description provided for @webAccessPasscode.
  ///
  /// In en, this message translates to:
  /// **'Passcode'**
  String get webAccessPasscode;

  /// No description provided for @webAccessAction.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get webAccessAction;

  /// No description provided for @webAccessConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting…'**
  String get webAccessConnecting;

  /// No description provided for @webAccessExpired.
  ///
  /// In en, this message translates to:
  /// **'Session ended. Enter the current access ID and passcode to reconnect.'**
  String get webAccessExpired;

  /// No description provided for @webAccessRetry.
  ///
  /// In en, this message translates to:
  /// **'Cannot reach the access service. Retrying automatically…'**
  String get webAccessRetry;

  /// No description provided for @webAccessRefused.
  ///
  /// In en, this message translates to:
  /// **'Access denied. Check the access ID and passcode on the booth computer.'**
  String get webAccessRefused;

  /// No description provided for @webMonitorHint.
  ///
  /// In en, this message translates to:
  /// **'Monitoring only. Take control to edit or change slides.'**
  String get webMonitorHint;

  /// No description provided for @webControlRequestHint.
  ///
  /// In en, this message translates to:
  /// **'To edit or change slides, select Monitoring, then Take browser control'**
  String get webControlRequestHint;

  /// No description provided for @webDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect this browser'**
  String get webDisconnect;

  /// No description provided for @webDisconnectHint.
  ///
  /// In en, this message translates to:
  /// **'End this session. You’ll need the access ID and passcode to reconnect.'**
  String get webDisconnectHint;

  /// No description provided for @webTakeControl.
  ///
  /// In en, this message translates to:
  /// **'Take browser control'**
  String get webTakeControl;

  /// No description provided for @webTakeControlHint.
  ///
  /// In en, this message translates to:
  /// **'The other browser will switch to Monitoring. The booth keeps control.'**
  String get webTakeControlHint;

  /// No description provided for @webReleaseControl.
  ///
  /// In en, this message translates to:
  /// **'Release browser control'**
  String get webReleaseControl;

  /// No description provided for @webControlTaken.
  ///
  /// In en, this message translates to:
  /// **'Control transferred to another browser'**
  String get webControlTaken;

  /// No description provided for @webControlUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Browser control is off or another browser has control'**
  String get webControlUnavailable;

  /// No description provided for @boothAllowWebControl.
  ///
  /// In en, this message translates to:
  /// **'Allow browser control'**
  String get boothAllowWebControl;

  /// No description provided for @boothAllowWebControlHint.
  ///
  /// In en, this message translates to:
  /// **'One browser can control the show. The booth keeps full control.'**
  String get boothAllowWebControlHint;

  /// No description provided for @boothControlledFromWeb.
  ///
  /// In en, this message translates to:
  /// **'A browser is operating remotely. This booth keeps full control.'**
  String get boothControlledFromWeb;

  /// No description provided for @webOperating.
  ///
  /// In en, this message translates to:
  /// **'Controlling'**
  String get webOperating;

  /// No description provided for @webOperatingHint.
  ///
  /// In en, this message translates to:
  /// **'This browser and the booth can control the show'**
  String get webOperatingHint;

  /// No description provided for @webReleaseControlHint.
  ///
  /// In en, this message translates to:
  /// **'Return this browser to monitoring. The booth keeps full control.'**
  String get webReleaseControlHint;

  /// No description provided for @boothControlSession.
  ///
  /// In en, this message translates to:
  /// **'Show control'**
  String get boothControlSession;

  /// No description provided for @webAccessWait.
  ///
  /// In en, this message translates to:
  /// **'Access is temporarily limited. Try again later.'**
  String get webAccessWait;

  /// No description provided for @webAccessUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The access service is unavailable. Try again.'**
  String get webAccessUnavailable;

  /// No description provided for @webBoothOnline.
  ///
  /// In en, this message translates to:
  /// **'Booth online'**
  String get webBoothOnline;

  /// No description provided for @webLastData.
  ///
  /// In en, this message translates to:
  /// **'Last known data. Live controls are paused.'**
  String get webLastData;

  /// No description provided for @webBoothLost.
  ///
  /// In en, this message translates to:
  /// **'Disconnected'**
  String get webBoothLost;

  /// No description provided for @webLastContact.
  ///
  /// In en, this message translates to:
  /// **'Last response at {time}'**
  String webLastContact(String time);

  /// No description provided for @coreConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting to the core…'**
  String get coreConnecting;

  /// No description provided for @outputsSending.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 output sending} other{{n} outputs sending}}'**
  String outputsSending(int n);

  /// No description provided for @withoutReceiver.
  ///
  /// In en, this message translates to:
  /// **'{n} without receiver'**
  String withoutReceiver(int n);

  /// No description provided for @viewing.
  ///
  /// In en, this message translates to:
  /// **'On air · {name}'**
  String viewing(String name);

  /// No description provided for @viewingNone.
  ///
  /// In en, this message translates to:
  /// **'Not on air'**
  String get viewingNone;

  /// No description provided for @backToLive.
  ///
  /// In en, this message translates to:
  /// **'Back to Live'**
  String get backToLive;

  /// No description provided for @backToEdit.
  ///
  /// In en, this message translates to:
  /// **'Back to rundown'**
  String get backToEdit;

  /// No description provided for @editDiscardText.
  ///
  /// In en, this message translates to:
  /// **'The draft has unsaved text'**
  String get editDiscardText;

  /// No description provided for @editDiscardTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard this draft?'**
  String get editDiscardTitle;

  /// No description provided for @editDiscardBody.
  ///
  /// In en, this message translates to:
  /// **'The title and lyrics are unsaved'**
  String get editDiscardBody;

  /// No description provided for @editKeepEditing.
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get editKeepEditing;

  /// No description provided for @editSongDraft.
  ///
  /// In en, this message translates to:
  /// **'Draft · {shortcut} to refine or save'**
  String editSongDraft(String shortcut);

  /// No description provided for @noteSlide.
  ///
  /// In en, this message translates to:
  /// **'Slide cleared'**
  String get noteSlide;

  /// No description provided for @noteMedia.
  ///
  /// In en, this message translates to:
  /// **'Background cleared'**
  String get noteMedia;

  /// No description provided for @noteProps.
  ///
  /// In en, this message translates to:
  /// **'Graphics cleared'**
  String get noteProps;

  /// No description provided for @noteAudio.
  ///
  /// In en, this message translates to:
  /// **'Audio layer cleared'**
  String get noteAudio;

  /// No description provided for @noteMessage.
  ///
  /// In en, this message translates to:
  /// **'Stage message cleared'**
  String get noteMessage;

  /// No description provided for @noteAll.
  ///
  /// In en, this message translates to:
  /// **'All cleared'**
  String get noteAll;

  /// No description provided for @noteLook.
  ///
  /// In en, this message translates to:
  /// **'Active preset · {name}'**
  String noteLook(String name);

  /// No description provided for @noteReset.
  ///
  /// In en, this message translates to:
  /// **'Timer reset · {name}'**
  String noteReset(String name);

  /// No description provided for @undo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// No description provided for @nothingToUndo.
  ///
  /// In en, this message translates to:
  /// **'Nothing to undo'**
  String get nothingToUndo;

  /// No description provided for @notSent.
  ///
  /// In en, this message translates to:
  /// **'No confirmation. Check Live before you retry.'**
  String get notSent;

  /// No description provided for @refused.
  ///
  /// In en, this message translates to:
  /// **'Screens unchanged. {why}'**
  String refused(String why);

  /// No description provided for @lostBanner.
  ///
  /// In en, this message translates to:
  /// **'Connection lost. Reconnecting…'**
  String get lostBanner;

  /// No description provided for @goTo.
  ///
  /// In en, this message translates to:
  /// **'Go to slide {n}'**
  String goTo(String n);

  /// No description provided for @nothingLive.
  ///
  /// In en, this message translates to:
  /// **'Nothing on air'**
  String get nothingLive;

  /// No description provided for @pressSpace.
  ///
  /// In en, this message translates to:
  /// **'Press Space to show the first slide'**
  String get pressSpace;

  /// No description provided for @notInLibrary.
  ///
  /// In en, this message translates to:
  /// **'Not in the library'**
  String get notInLibrary;

  /// No description provided for @noPlaylist.
  ///
  /// In en, this message translates to:
  /// **'No rundown yet'**
  String get noPlaylist;

  /// No description provided for @auto.
  ///
  /// In en, this message translates to:
  /// **'Follow card'**
  String get auto;

  /// No description provided for @autoTag.
  ///
  /// In en, this message translates to:
  /// **'From card'**
  String get autoTag;

  /// No description provided for @autoLookTip.
  ///
  /// In en, this message translates to:
  /// **'Use the slide preset or the default for its content type'**
  String get autoLookTip;

  /// No description provided for @kindFullPicture.
  ///
  /// In en, this message translates to:
  /// **'Announcement'**
  String get kindFullPicture;

  /// No description provided for @kindLyrics.
  ///
  /// In en, this message translates to:
  /// **'Lyrics'**
  String get kindLyrics;

  /// No description provided for @kindScripture.
  ///
  /// In en, this message translates to:
  /// **'Scripture'**
  String get kindScripture;

  /// No description provided for @kindPresentation.
  ///
  /// In en, this message translates to:
  /// **'Sermon'**
  String get kindPresentation;

  /// No description provided for @nextIn.
  ///
  /// In en, this message translates to:
  /// **'In {time}'**
  String nextIn(String time);

  /// No description provided for @nextAfterVideo.
  ///
  /// In en, this message translates to:
  /// **'After the video'**
  String get nextAfterVideo;

  /// No description provided for @noLooks.
  ///
  /// In en, this message translates to:
  /// **'No display presets'**
  String get noLooks;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @tileFit.
  ///
  /// In en, this message translates to:
  /// **'Fit to panel'**
  String get tileFit;

  /// No description provided for @tileSmall.
  ///
  /// In en, this message translates to:
  /// **'Small previews'**
  String get tileSmall;

  /// No description provided for @tileLarge.
  ///
  /// In en, this message translates to:
  /// **'Large previews'**
  String get tileLarge;

  /// No description provided for @liveEditBar.
  ///
  /// In en, this message translates to:
  /// **'The screens update as you type'**
  String get liveEditBar;

  /// No description provided for @mediaItem.
  ///
  /// In en, this message translates to:
  /// **'Media'**
  String get mediaItem;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @keysTitle.
  ///
  /// In en, this message translates to:
  /// **'Keys'**
  String get keysTitle;

  /// No description provided for @moreMessages.
  ///
  /// In en, this message translates to:
  /// **'More messages'**
  String get moreMessages;

  /// No description provided for @moreMessagesShort.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get moreMessagesShort;

  /// No description provided for @moreSongParts.
  ///
  /// In en, this message translates to:
  /// **'More song sections'**
  String get moreSongParts;

  /// No description provided for @laterBuild.
  ///
  /// In en, this message translates to:
  /// **'Not available yet'**
  String get laterBuild;

  /// No description provided for @stageNote.
  ///
  /// In en, this message translates to:
  /// **'Stage note'**
  String get stageNote;

  /// No description provided for @deviceMissing.
  ///
  /// In en, this message translates to:
  /// **'Audio device {device} is unavailable. Check the computer’s sound output.'**
  String deviceMissing(String device);

  /// No description provided for @defaultDevice.
  ///
  /// In en, this message translates to:
  /// **'Default audio device'**
  String get defaultDevice;

  /// No description provided for @videoSound.
  ///
  /// In en, this message translates to:
  /// **'Video audio · {name}'**
  String videoSound(String name);

  /// No description provided for @clip.
  ///
  /// In en, this message translates to:
  /// **'Clip'**
  String get clip;

  /// No description provided for @clipReset.
  ///
  /// In en, this message translates to:
  /// **'Audio reached the limit. Reset the peak indicator.'**
  String get clipReset;

  /// No description provided for @level.
  ///
  /// In en, this message translates to:
  /// **'Output level'**
  String get level;

  /// No description provided for @stageOnly.
  ///
  /// In en, this message translates to:
  /// **'Stage only'**
  String get stageOnly;

  /// No description provided for @searchEverywhere.
  ///
  /// In en, this message translates to:
  /// **'Search all'**
  String get searchEverywhere;

  /// No description provided for @searchHint.
  ///
  /// In en, this message translates to:
  /// **'Find songs, verses or menus'**
  String get searchHint;

  /// No description provided for @translation.
  ///
  /// In en, this message translates to:
  /// **'Translation'**
  String get translation;

  /// No description provided for @newTestamentOnly.
  ///
  /// In en, this message translates to:
  /// **'Matthew to Revelation only'**
  String get newTestamentOnly;

  /// No description provided for @verses.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 verse} other{{n} verses}}'**
  String verses(int n);

  /// No description provided for @firstVerses.
  ///
  /// In en, this message translates to:
  /// **'Showing the first {n} verses. Add a word to narrow the results.'**
  String firstVerses(int n);

  /// No description provided for @noVerses.
  ///
  /// In en, this message translates to:
  /// **'No verse in {bible} has all of “{words}”. Try fewer words.'**
  String noVerses(String bible, String words);

  /// No description provided for @notInBible.
  ///
  /// In en, this message translates to:
  /// **'{bible} has only Matthew to Revelation. Choose another translation for “{reference}”.'**
  String notInBible(String bible, String reference);

  /// No description provided for @noSuchVerse.
  ///
  /// In en, this message translates to:
  /// **'{bible} has no verses for “{reference}”. Check the chapter and verse.'**
  String noSuchVerse(String bible, String reference);

  /// No description provided for @biblesLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading Bibles…'**
  String get biblesLoading;

  /// No description provided for @biblesUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Reload Bibles'**
  String get biblesUnavailable;

  /// No description provided for @resumeInterruptedPage.
  ///
  /// In en, this message translates to:
  /// **'Return to presentation · slide {number}'**
  String resumeInterruptedPage(Object number);

  /// No description provided for @cueInterruptedPage.
  ///
  /// In en, this message translates to:
  /// **'Cue presentation · slide {number}'**
  String cueInterruptedPage(Object number);

  /// No description provided for @addScripture.
  ///
  /// In en, this message translates to:
  /// **'Add and cue'**
  String get addScripture;

  /// No description provided for @choose.
  ///
  /// In en, this message translates to:
  /// **'Choose'**
  String get choose;

  /// No description provided for @pickPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Select a rundown first'**
  String get pickPlaylist;

  /// No description provided for @scriptureAdded.
  ///
  /// In en, this message translates to:
  /// **'Next in the rundown · {name}. Press Space to show it.'**
  String scriptureAdded(String name);

  /// No description provided for @noMatch.
  ///
  /// In en, this message translates to:
  /// **'No results for “{query}”. Try fewer words.'**
  String noMatch(String query);

  /// No description provided for @kindSong.
  ///
  /// In en, this message translates to:
  /// **'Song'**
  String get kindSong;

  /// No description provided for @kindReading.
  ///
  /// In en, this message translates to:
  /// **'Reading'**
  String get kindReading;

  /// No description provided for @kindDeck.
  ///
  /// In en, this message translates to:
  /// **'Presentation'**
  String get kindDeck;

  /// No description provided for @kindItem.
  ///
  /// In en, this message translates to:
  /// **'Rundown card'**
  String get kindItem;

  /// No description provided for @kindAction.
  ///
  /// In en, this message translates to:
  /// **'Action'**
  String get kindAction;

  /// No description provided for @kindBible.
  ///
  /// In en, this message translates to:
  /// **'Bible · {bible}'**
  String kindBible(String bible);

  /// No description provided for @notInPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Not in rundown'**
  String get notInPlaylist;

  /// No description provided for @paletteCue.
  ///
  /// In en, this message translates to:
  /// **'Cue'**
  String get paletteCue;

  /// No description provided for @paletteViewCard.
  ///
  /// In en, this message translates to:
  /// **'View card'**
  String get paletteViewCard;

  /// No description provided for @paletteViewTip.
  ///
  /// In en, this message translates to:
  /// **'View slides without changing the next cue'**
  String get paletteViewTip;

  /// No description provided for @paletteGoesLive.
  ///
  /// In en, this message translates to:
  /// **'Changes Live'**
  String get paletteGoesLive;

  /// No description provided for @paletteCueExisting.
  ///
  /// In en, this message translates to:
  /// **'Cue saved card'**
  String get paletteCueExisting;

  /// No description provided for @paletteOpen.
  ///
  /// In en, this message translates to:
  /// **'Cue without adding'**
  String get paletteOpen;

  /// No description provided for @paletteGo.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get paletteGo;

  /// No description provided for @findKeys.
  ///
  /// In en, this message translates to:
  /// **'keyboard shortcuts hotkeys'**
  String get findKeys;

  /// No description provided for @findAddContent.
  ///
  /// In en, this message translates to:
  /// **'add content presentation slides song lyrics picture video poster scripture'**
  String get findAddContent;

  /// No description provided for @findLibrary.
  ///
  /// In en, this message translates to:
  /// **'library collection songs lyrics media files'**
  String get findLibrary;

  /// No description provided for @findPresets.
  ///
  /// In en, this message translates to:
  /// **'display presets design styles font color text layout'**
  String get findPresets;

  /// No description provided for @findOutputs.
  ///
  /// In en, this message translates to:
  /// **'outputs screen projector monitor TV OBS NDI stage audience'**
  String get findOutputs;

  /// No description provided for @findStageTimer.
  ///
  /// In en, this message translates to:
  /// **'stage timer countdown clock'**
  String get findStageTimer;

  /// No description provided for @findReadiness.
  ///
  /// In en, this message translates to:
  /// **'readiness check issues system connection'**
  String get findReadiness;

  /// No description provided for @findSettings.
  ///
  /// In en, this message translates to:
  /// **'settings setup options preferences pengaturan setelan'**
  String get findSettings;

  /// No description provided for @findUndo.
  ///
  /// In en, this message translates to:
  /// **'undo revert back urungkan batalkan'**
  String get findUndo;

  /// No description provided for @findSegmentMedia.
  ///
  /// In en, this message translates to:
  /// **'countdown music background logo segment media hitung mundur musik latar'**
  String get findSegmentMedia;

  /// No description provided for @findSongOrder.
  ///
  /// In en, this message translates to:
  /// **'chorus verse bridge refrain repeat order reff bait'**
  String get findSongOrder;

  /// No description provided for @findSlideRemote.
  ///
  /// In en, this message translates to:
  /// **'remote clicker presenter pointer phone page up down'**
  String get findSlideRemote;

  /// No description provided for @helpJumpTopic.
  ///
  /// In en, this message translates to:
  /// **'Jump in a song'**
  String get helpJumpTopic;

  /// No description provided for @helpRemoteTopic.
  ///
  /// In en, this message translates to:
  /// **'Use a slide remote'**
  String get helpRemoteTopic;

  /// No description provided for @paletteRun.
  ///
  /// In en, this message translates to:
  /// **'Run'**
  String get paletteRun;

  /// No description provided for @actLook.
  ///
  /// In en, this message translates to:
  /// **'Apply preset · {name}'**
  String actLook(String name);

  /// No description provided for @actTimerStart.
  ///
  /// In en, this message translates to:
  /// **'Start timer · {name}'**
  String actTimerStart(String name);

  /// No description provided for @actTimerPause.
  ///
  /// In en, this message translates to:
  /// **'Pause timer · {name}'**
  String actTimerPause(String name);

  /// No description provided for @actTimerReset.
  ///
  /// In en, this message translates to:
  /// **'Reset timer · {name}'**
  String actTimerReset(String name);

  /// No description provided for @actOpen.
  ///
  /// In en, this message translates to:
  /// **'Open {workspace}'**
  String actOpen(String workspace);

  /// Status line after the spelling net corrected text that came in; Undo puts it back.
  ///
  /// In en, this message translates to:
  /// **'Spelling corrected in {name}: {n, plural, =1{1 place} other{{n} places}}'**
  String noteCorrected(int n, String name);

  /// No description provided for @editArrangement.
  ///
  /// In en, this message translates to:
  /// **'Song order in the library'**
  String get editArrangement;

  /// No description provided for @editEveryGroup.
  ///
  /// In en, this message translates to:
  /// **'Lyric order without repeats'**
  String get editEveryGroup;

  /// No description provided for @editAddTo.
  ///
  /// In en, this message translates to:
  /// **'Add {group} to the order'**
  String editAddTo(String group);

  /// No description provided for @editMoveEarlier.
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get editMoveEarlier;

  /// No description provided for @editMoveLater.
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get editMoveLater;

  /// No description provided for @editTakeOut.
  ///
  /// In en, this message translates to:
  /// **'Remove from order'**
  String get editTakeOut;

  /// No description provided for @editHelp.
  ///
  /// In en, this message translates to:
  /// **'[Verse 1] starts a section. A blank line starts a slide.'**
  String get editHelp;

  /// No description provided for @editLyrics.
  ///
  /// In en, this message translates to:
  /// **'Lyrics'**
  String get editLyrics;

  /// No description provided for @editName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get editName;

  /// No description provided for @editSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get editSaved;

  /// No description provided for @editSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving'**
  String get editSaving;

  /// No description provided for @planPdfUnavailable.
  ///
  /// In en, this message translates to:
  /// **'PDFium is unavailable at the booth. Ask the booth operator to update myPresenter, then try again.'**
  String get planPdfUnavailable;

  /// No description provided for @planPdfUnreadable.
  ///
  /// In en, this message translates to:
  /// **'The booth can’t open this PDF. Export it again and select the new file.'**
  String get planPdfUnreadable;

  /// No description provided for @planPdfPassword.
  ///
  /// In en, this message translates to:
  /// **'Password required. Select an unlocked PDF.'**
  String get planPdfPassword;

  /// No description provided for @planDeckEmpty.
  ///
  /// In en, this message translates to:
  /// **'No slides found. Select a file with slides.'**
  String get planDeckEmpty;

  /// No description provided for @editConflict.
  ///
  /// In en, this message translates to:
  /// **'This presentation changed at the booth. Your changes are unsaved.'**
  String get editConflict;

  /// No description provided for @editUseBooth.
  ///
  /// In en, this message translates to:
  /// **'Use booth version…'**
  String get editUseBooth;

  /// No description provided for @editUseMine.
  ///
  /// In en, this message translates to:
  /// **'Use my version…'**
  String get editUseMine;

  /// No description provided for @editDiscardDraft.
  ///
  /// In en, this message translates to:
  /// **'Discard your changes?'**
  String get editDiscardDraft;

  /// No description provided for @editDiscardEffect.
  ///
  /// In en, this message translates to:
  /// **'The latest version from the booth will replace this draft'**
  String get editDiscardEffect;

  /// No description provided for @editReplaceBooth.
  ///
  /// In en, this message translates to:
  /// **'Replace the booth version?'**
  String get editReplaceBooth;

  /// No description provided for @editReplaceEffect.
  ///
  /// In en, this message translates to:
  /// **'This overwrites other operators’ changes. If the presentation is live, the screens update immediately.'**
  String get editReplaceEffect;

  /// No description provided for @editReplaceAction.
  ///
  /// In en, this message translates to:
  /// **'Replace booth version'**
  String get editReplaceAction;

  /// No description provided for @editReloadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load the booth version. Your draft is still here.'**
  String get editReloadFailed;

  /// No description provided for @editHeld.
  ///
  /// In en, this message translates to:
  /// **'Unsaved'**
  String get editHeld;

  /// No description provided for @editNotSaved.
  ///
  /// In en, this message translates to:
  /// **'Offline. Changes sync when the booth reconnects.'**
  String get editNotSaved;

  /// No description provided for @editRefused.
  ///
  /// In en, this message translates to:
  /// **'Not saved: {reason}'**
  String editRefused(String reason);

  /// No description provided for @editOnAir.
  ///
  /// In en, this message translates to:
  /// **'The screens update as you type'**
  String get editOnAir;

  /// No description provided for @editMeaning.
  ///
  /// In en, this message translates to:
  /// **'This edit may change the song’s meaning ({changes}). Choose which words to keep.'**
  String editMeaning(String changes);

  /// No description provided for @editChange.
  ///
  /// In en, this message translates to:
  /// **'“{before}” to “{after}”'**
  String editChange(String before, String after);

  /// No description provided for @editKeepChange.
  ///
  /// In en, this message translates to:
  /// **'Keep my change'**
  String get editKeepChange;

  /// No description provided for @editPutBack.
  ///
  /// In en, this message translates to:
  /// **'Restore original words'**
  String get editPutBack;

  /// No description provided for @editSuggestion.
  ///
  /// In en, this message translates to:
  /// **'Suggestion: “{before}” to “{after}”'**
  String editSuggestion(String before, String after);

  /// No description provided for @editAccept.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get editAccept;

  /// No description provided for @editKeepTyped.
  ///
  /// In en, this message translates to:
  /// **'Keep as typed'**
  String get editKeepTyped;

  /// No description provided for @editSuggestions.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 spelling suggestion is underlined.} other{{n} spelling suggestions are underlined.}} Press {shortcut} for the next suggestion.'**
  String editSuggestions(int n, String shortcut);

  /// No description provided for @editCorrected.
  ///
  /// In en, this message translates to:
  /// **'Corrected “{before}” to “{after}”'**
  String editCorrected(String before, String after);

  /// No description provided for @editPictures.
  ///
  /// In en, this message translates to:
  /// **'These slides are images. You cannot edit the text.'**
  String get editPictures;

  /// No description provided for @editNothing.
  ///
  /// In en, this message translates to:
  /// **'In Live, select a card. Press {shortcut} to edit it.'**
  String editNothing(String shortcut);

  /// No description provided for @editOpening.
  ///
  /// In en, this message translates to:
  /// **'Opening card…'**
  String get editOpening;

  /// No description provided for @editOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open this card. Try again.'**
  String get editOpenFailed;

  /// No description provided for @setlistPaste.
  ///
  /// In en, this message translates to:
  /// **'Paste song list'**
  String get setlistPaste;

  /// No description provided for @setlistTitles.
  ///
  /// In en, this message translates to:
  /// **'Song list'**
  String get setlistTitles;

  /// No description provided for @setlistHint.
  ///
  /// In en, this message translates to:
  /// **'Enter one title per line. To include lyrics, number the titles and put the lyrics below each one.'**
  String get setlistHint;

  /// No description provided for @setlistMatches.
  ///
  /// In en, this message translates to:
  /// **'Library matches'**
  String get setlistMatches;

  /// No description provided for @setlistMatching.
  ///
  /// In en, this message translates to:
  /// **'Finding songs…'**
  String get setlistMatching;

  /// No description provided for @operatorNote.
  ///
  /// In en, this message translates to:
  /// **'Note from myPlan'**
  String get operatorNote;

  /// No description provided for @operatorNoteCurrent.
  ///
  /// In en, this message translates to:
  /// **'Note for current card'**
  String get operatorNoteCurrent;

  /// No description provided for @setlistMissing.
  ///
  /// In en, this message translates to:
  /// **'No matching songs'**
  String get setlistMissing;

  /// No description provided for @setlistFixTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit title'**
  String get setlistFixTitle;

  /// No description provided for @setlistProgress.
  ///
  /// In en, this message translates to:
  /// **'{ready} of {count} ready'**
  String setlistProgress(int ready, int count);

  /// No description provided for @setlistEmpty.
  ///
  /// In en, this message translates to:
  /// **'If a song has several versions, select the one to sing'**
  String get setlistEmpty;

  /// No description provided for @setlistOffline.
  ///
  /// In en, this message translates to:
  /// **'Library unavailable. Check the connection to the booth.'**
  String get setlistOffline;

  /// No description provided for @setlistUnconfirmed.
  ///
  /// In en, this message translates to:
  /// **'The booth did not confirm the songs. Check the connection and the rundown.'**
  String get setlistUnconfirmed;

  /// No description provided for @setlistChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose a version'**
  String get setlistChoose;

  /// No description provided for @setlistAdd.
  ///
  /// In en, this message translates to:
  /// **'Add {count, plural, =1{one song} other{{count} songs}} to {segment}'**
  String setlistAdd(int count, String segment);

  /// No description provided for @setlistAdded.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{One song} other{{count} songs}} added to {segment}'**
  String setlistAdded(int count, String segment);

  /// No description provided for @editSlides.
  ///
  /// In en, this message translates to:
  /// **'Slides'**
  String get editSlides;

  /// No description provided for @editPreviewAs.
  ///
  /// In en, this message translates to:
  /// **'Preview as'**
  String get editPreviewAs;

  /// No description provided for @editReviewWrap.
  ///
  /// In en, this message translates to:
  /// **'Check a line break'**
  String get editReviewWrap;

  /// No description provided for @editLowerThird.
  ///
  /// In en, this message translates to:
  /// **'The text wraps. Widen the text box or split the slide.'**
  String get editLowerThird;

  /// No description provided for @editNewSong.
  ///
  /// In en, this message translates to:
  /// **'Create song'**
  String get editNewSong;

  /// No description provided for @editNameHint.
  ///
  /// In en, this message translates to:
  /// **'Song title (defaults to first line)'**
  String get editNameHint;

  /// No description provided for @editLinesPerSlide.
  ///
  /// In en, this message translates to:
  /// **'Lines per slide'**
  String get editLinesPerSlide;

  /// No description provided for @editPasteHint.
  ///
  /// In en, this message translates to:
  /// **'Paste or type lyrics'**
  String get editPasteHint;

  /// No description provided for @editCorrections.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =0{No spelling corrections} =1{1 spelling correction} other{{n} spelling corrections}}'**
  String editCorrections(int n);

  /// No description provided for @editSave.
  ///
  /// In en, this message translates to:
  /// **'Save in {library}'**
  String editSave(String library);

  /// No description provided for @editCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get editCancel;

  /// No description provided for @editAddToSegment.
  ///
  /// In en, this message translates to:
  /// **'Add to {segment}'**
  String editAddToSegment(String segment);

  /// No description provided for @editReflowOptions.
  ///
  /// In en, this message translates to:
  /// **'Lyric settings'**
  String get editReflowOptions;

  /// No description provided for @editReflowAuto.
  ///
  /// In en, this message translates to:
  /// **'Fit to screens'**
  String get editReflowAuto;

  /// No description provided for @editFitSaved.
  ///
  /// In en, this message translates to:
  /// **'Check slide breaks'**
  String get editFitSaved;

  /// No description provided for @editFitSavedFits.
  ///
  /// In en, this message translates to:
  /// **'Slides fit the screens'**
  String get editFitSavedFits;

  /// No description provided for @editFitSavedApply.
  ///
  /// In en, this message translates to:
  /// **'Apply breaks'**
  String get editFitSavedApply;

  /// No description provided for @editFitSavedApplied.
  ///
  /// In en, this message translates to:
  /// **'Slide breaks saved'**
  String get editFitSavedApplied;

  /// No description provided for @lyricSplitLive.
  ///
  /// In en, this message translates to:
  /// **'The current slide stays on air. Select it again or advance to use the new breaks.'**
  String get lyricSplitLive;

  /// No description provided for @libraryPosterUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Preview unavailable'**
  String get libraryPosterUnavailable;

  /// No description provided for @editFitSavedChanged.
  ///
  /// In en, this message translates to:
  /// **'Song or screens changed. Check slide breaks again.'**
  String get editFitSavedChanged;

  /// No description provided for @editFitSavedOnAir.
  ///
  /// In en, this message translates to:
  /// **'Apply the breaks when this song is off air'**
  String get editFitSavedOnAir;

  /// No description provided for @editFitSavedPending.
  ///
  /// In en, this message translates to:
  /// **'Save the lyrics first'**
  String get editFitSavedPending;

  /// No description provided for @editFitSavedFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not check the slide breaks. Try again.'**
  String get editFitSavedFailed;

  /// No description provided for @editFitSavedCount.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{Add one slide} other{Add {n} slides}}'**
  String editFitSavedCount(int n);

  /// No description provided for @editReflowPreparing.
  ///
  /// In en, this message translates to:
  /// **'Checking words and arranging slides'**
  String get editReflowPreparing;

  /// No description provided for @editReflowRetry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get editReflowRetry;

  /// No description provided for @editReflowIssue.
  ///
  /// In en, this message translates to:
  /// **'{section} needs more space on {screen}.'**
  String editReflowIssue(String section, String screen);

  /// No description provided for @editReflowSongBox.
  ///
  /// In en, this message translates to:
  /// **'the lyric box'**
  String get editReflowSongBox;

  /// No description provided for @editSectionChoose.
  ///
  /// In en, this message translates to:
  /// **'Which part repeats at {heading}?'**
  String editSectionChoose(String heading);

  /// No description provided for @editSectionAmbiguous.
  ///
  /// In en, this message translates to:
  /// **'Line {line} matches several sections ({heading}). Add the section number.'**
  String editSectionAmbiguous(int line, String heading);

  /// No description provided for @editSectionMissing.
  ///
  /// In en, this message translates to:
  /// **'Line {line} refers to {heading}. Add the missing lyrics or correct the heading.'**
  String editSectionMissing(int line, String heading);

  /// No description provided for @editSectionTooManyRepeats.
  ///
  /// In en, this message translates to:
  /// **'Line {line} repeats a section more than 100 times. Check the number.'**
  String editSectionTooManyRepeats(int line);

  /// No description provided for @editGoToLyricLine.
  ///
  /// In en, this message translates to:
  /// **'Go to line {line}'**
  String editGoToLyricLine(int line);

  /// No description provided for @editPasteMissingSegment.
  ///
  /// In en, this message translates to:
  /// **'Segment unavailable. Select another segment.'**
  String get editPasteMissingSegment;

  /// No description provided for @liveNextCue.
  ///
  /// In en, this message translates to:
  /// **'Next cue'**
  String get liveNextCue;

  /// No description provided for @healthRateImmediate.
  ///
  /// In en, this message translates to:
  /// **'The new frame rate applies to all outputs immediately.'**
  String get healthRateImmediate;

  /// No description provided for @livePrepareSlide.
  ///
  /// In en, this message translates to:
  /// **'Cue from slide {n}'**
  String livePrepareSlide(int n);

  /// No description provided for @liveScreensHidden.
  ///
  /// In en, this message translates to:
  /// **'Hidden · {screens}'**
  String liveScreensHidden(String screens);

  /// No description provided for @editReviewHiddenTip.
  ///
  /// In en, this message translates to:
  /// **'Check hidden screens. Opens Display in Live. All screens stay the same. Press F12 to return to Edit.'**
  String get editReviewHiddenTip;

  /// No description provided for @stagePreparedLocal.
  ///
  /// In en, this message translates to:
  /// **'Stage still follows Live.'**
  String get stagePreparedLocal;

  /// No description provided for @livePrepared.
  ///
  /// In en, this message translates to:
  /// **'Cued'**
  String get livePrepared;

  /// No description provided for @livePreparedLocal.
  ///
  /// In en, this message translates to:
  /// **'Cued · Screens unchanged'**
  String get livePreparedLocal;

  /// No description provided for @liveSongPointer.
  ///
  /// In en, this message translates to:
  /// **'Click to go live. Right-click to cue.'**
  String get liveSongPointer;

  /// No description provided for @editNextOnAir.
  ///
  /// In en, this message translates to:
  /// **'Next in Live'**
  String get editNextOnAir;

  /// No description provided for @liveStageTimers.
  ///
  /// In en, this message translates to:
  /// **'Stage timers'**
  String get liveStageTimers;

  /// No description provided for @liveStageTimer.
  ///
  /// In en, this message translates to:
  /// **'Stage timer'**
  String get liveStageTimer;

  /// No description provided for @setStageTimer.
  ///
  /// In en, this message translates to:
  /// **'Set Stage timer'**
  String get setStageTimer;

  /// No description provided for @saveStageTimer.
  ///
  /// In en, this message translates to:
  /// **'Save timer'**
  String get saveStageTimer;

  /// No description provided for @removeStageTimer.
  ///
  /// In en, this message translates to:
  /// **'Remove timer'**
  String get removeStageTimer;

  /// No description provided for @stageTimerSaved.
  ///
  /// In en, this message translates to:
  /// **'Stage timer saved'**
  String get stageTimerSaved;

  /// No description provided for @stageTimerRemoved.
  ///
  /// In en, this message translates to:
  /// **'Stage timer removed'**
  String get stageTimerRemoved;

  /// No description provided for @segmentStageTimerHint.
  ///
  /// In en, this message translates to:
  /// **'The timer starts with the first live card. It continues when you change songs or slides. The audience does not see it.'**
  String get segmentStageTimerHint;

  /// No description provided for @segmentStageTimerLive.
  ///
  /// In en, this message translates to:
  /// **'Changes apply the next time this segment starts. The current timer stays the same.'**
  String get segmentStageTimerLive;

  /// No description provided for @stageTimerHint.
  ///
  /// In en, this message translates to:
  /// **'Stage only'**
  String get stageTimerHint;

  /// No description provided for @stageTimerPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get stageTimerPaused;

  /// No description provided for @stageTimerEnded.
  ///
  /// In en, this message translates to:
  /// **'Stage timer ended'**
  String get stageTimerEnded;

  /// No description provided for @stageTimerEnd.
  ///
  /// In en, this message translates to:
  /// **'End timer'**
  String get stageTimerEnd;

  /// No description provided for @stageTimerStart.
  ///
  /// In en, this message translates to:
  /// **'Start timer'**
  String get stageTimerStart;

  /// No description provided for @stageTimerResume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get stageTimerResume;

  /// No description provided for @stageTimerHidden.
  ///
  /// In en, this message translates to:
  /// **'Stage is hidden'**
  String get stageTimerHidden;

  /// No description provided for @stageTimerLength.
  ///
  /// In en, this message translates to:
  /// **'Minutes or mm:ss'**
  String get stageTimerLength;

  /// No description provided for @liveAudio.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get liveAudio;

  /// No description provided for @liveStartCue.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get liveStartCue;

  /// No description provided for @liveAdvanceCue.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get liveAdvanceCue;

  /// No description provided for @liveAdvanceInEdit.
  ///
  /// In en, this message translates to:
  /// **'Advance Live'**
  String get liveAdvanceInEdit;

  /// No description provided for @practiceAfterLive.
  ///
  /// In en, this message translates to:
  /// **'Practice is available after Live'**
  String get practiceAfterLive;

  /// No description provided for @findPractice.
  ///
  /// In en, this message translates to:
  /// **'practice rehearsal simulation rehearse'**
  String get findPractice;

  /// No description provided for @spaceKey.
  ///
  /// In en, this message translates to:
  /// **'Space'**
  String get spaceKey;

  /// No description provided for @liveTextOnly.
  ///
  /// In en, this message translates to:
  /// **'Cue text only'**
  String get liveTextOnly;

  /// No description provided for @liveNoPreview.
  ///
  /// In en, this message translates to:
  /// **'No preview'**
  String get liveNoPreview;

  /// No description provided for @liveHiddenCount.
  ///
  /// In en, this message translates to:
  /// **'{n} hidden'**
  String liveHiddenCount(int n);

  /// No description provided for @liveEnlarge.
  ///
  /// In en, this message translates to:
  /// **'Enlarge preview'**
  String get liveEnlarge;

  /// No description provided for @liveScreens.
  ///
  /// In en, this message translates to:
  /// **'Screens'**
  String get liveScreens;

  /// No description provided for @livePresets.
  ///
  /// In en, this message translates to:
  /// **'Presets'**
  String get livePresets;

  /// No description provided for @liveScreensTip.
  ///
  /// In en, this message translates to:
  /// **'Show or hide content on each screen'**
  String get liveScreensTip;

  /// No description provided for @liveVisibility.
  ///
  /// In en, this message translates to:
  /// **'Show content on'**
  String get liveVisibility;

  /// No description provided for @livePresetActive.
  ///
  /// In en, this message translates to:
  /// **'Active preset · {name}'**
  String livePresetActive(String name);

  /// No description provided for @liveCardLayout.
  ///
  /// In en, this message translates to:
  /// **'Using the card’s layout'**
  String get liveCardLayout;

  /// No description provided for @liveOutputHidden.
  ///
  /// In en, this message translates to:
  /// **'Content hidden'**
  String get liveOutputHidden;

  /// No description provided for @liveOutputResume.
  ///
  /// In en, this message translates to:
  /// **'Show the current slide on this screen'**
  String get liveOutputResume;

  /// No description provided for @liveOutputHide.
  ///
  /// In en, this message translates to:
  /// **'Hide content on this screen'**
  String get liveOutputHide;

  /// No description provided for @liveClickToCue.
  ///
  /// In en, this message translates to:
  /// **'Click to cue. Click again or press Space to go live.'**
  String get liveClickToCue;

  /// No description provided for @liveSongClick.
  ///
  /// In en, this message translates to:
  /// **'Select a section or slide to show it live'**
  String get liveSongClick;

  /// No description provided for @liveSectionFromSlide.
  ///
  /// In en, this message translates to:
  /// **'Show this section from slide {n}'**
  String liveSectionFromSlide(int n);

  /// No description provided for @liveSending.
  ///
  /// In en, this message translates to:
  /// **'Sending…'**
  String get liveSending;

  /// No description provided for @liveCancelCue.
  ///
  /// In en, this message translates to:
  /// **'Cancel cue'**
  String get liveCancelCue;

  /// No description provided for @liveReturnCue.
  ///
  /// In en, this message translates to:
  /// **'Resume rundown order'**
  String get liveReturnCue;

  /// No description provided for @liveTimerSet.
  ///
  /// In en, this message translates to:
  /// **'Set time left'**
  String get liveTimerSet;

  /// No description provided for @liveTimerInput.
  ///
  /// In en, this message translates to:
  /// **'Time left (mm:ss)'**
  String get liveTimerInput;

  /// No description provided for @liveNoTimers.
  ///
  /// In en, this message translates to:
  /// **'No timers in this library'**
  String get liveNoTimers;

  /// No description provided for @liveNoTracks.
  ///
  /// In en, this message translates to:
  /// **'No music in this library'**
  String get liveNoTracks;

  /// No description provided for @livePrepareNext.
  ///
  /// In en, this message translates to:
  /// **'Cue this card'**
  String get livePrepareNext;

  /// No description provided for @liveTools.
  ///
  /// In en, this message translates to:
  /// **'Live tools'**
  String get liveTools;

  /// No description provided for @livePrepareMedia.
  ///
  /// In en, this message translates to:
  /// **'Prepare media'**
  String get livePrepareMedia;

  /// No description provided for @liveMediaMeta.
  ///
  /// In en, this message translates to:
  /// **'Picture or video'**
  String get liveMediaMeta;

  /// No description provided for @liveMediaChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose file…'**
  String get liveMediaChoose;

  /// No description provided for @liveMediaPaste.
  ///
  /// In en, this message translates to:
  /// **'Paste file path'**
  String get liveMediaPaste;

  /// No description provided for @liveMediaPreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing the file…'**
  String get liveMediaPreparing;

  /// No description provided for @liveMediaPathError.
  ///
  /// In en, this message translates to:
  /// **'Select an image or video, or paste its full path'**
  String get liveMediaPathError;

  /// No description provided for @liveMediaNeedsRundown.
  ///
  /// In en, this message translates to:
  /// **'Open a rundown to add media'**
  String get liveMediaNeedsRundown;

  /// No description provided for @liveMediaAddAtEnd.
  ///
  /// In en, this message translates to:
  /// **'Add at end'**
  String get liveMediaAddAtEnd;

  /// No description provided for @liveMediaAddAfter.
  ///
  /// In en, this message translates to:
  /// **'Add after {name}'**
  String liveMediaAddAfter(String name);

  /// No description provided for @orderCard.
  ///
  /// In en, this message translates to:
  /// **'This card only'**
  String get orderCard;

  /// No description provided for @orderTemplate.
  ///
  /// In en, this message translates to:
  /// **'This template'**
  String get orderTemplate;

  /// No description provided for @orderDrag.
  ///
  /// In en, this message translates to:
  /// **'Drag to reorder'**
  String get orderDrag;

  /// No description provided for @orderAdd.
  ///
  /// In en, this message translates to:
  /// **'Add section'**
  String get orderAdd;

  /// No description provided for @orderUntitled.
  ///
  /// In en, this message translates to:
  /// **'Section {n}'**
  String orderUntitled(int n);

  /// No description provided for @orderActions.
  ///
  /// In en, this message translates to:
  /// **'Actions for {name} at position {n}'**
  String orderActions(String name, int n);

  /// No description provided for @orderStale.
  ///
  /// In en, this message translates to:
  /// **'The card changed. Open the song order again.'**
  String get orderStale;

  /// No description provided for @orderFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the order. Try again.'**
  String get orderFailed;

  /// No description provided for @orderUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This card uses part of the song. Keep its first and last slides.'**
  String get orderUnavailable;

  /// No description provided for @orderLibraryLive.
  ///
  /// In en, this message translates to:
  /// **'The song is live. Change the default order after the song ends.'**
  String get orderLibraryLive;

  /// No description provided for @orderNoSection.
  ///
  /// In en, this message translates to:
  /// **'Type [Verse 1] or [Chorus] above the lyrics'**
  String get orderNoSection;

  /// No description provided for @orderUnavailableSection.
  ///
  /// In en, this message translates to:
  /// **'No active slides'**
  String get orderUnavailableSection;

  /// No description provided for @orderUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo order change'**
  String get orderUndo;

  /// No description provided for @orderKey.
  ///
  /// In en, this message translates to:
  /// **'Press {key} in Live to go to this section'**
  String orderKey(String key);

  /// No description provided for @livePartKey.
  ///
  /// In en, this message translates to:
  /// **'Press {key} to show this section immediately'**
  String livePartKey(String key);

  /// No description provided for @orderSave.
  ///
  /// In en, this message translates to:
  /// **'Saving order…'**
  String get orderSave;

  /// No description provided for @lyricOptions.
  ///
  /// In en, this message translates to:
  /// **'Review options'**
  String get lyricOptions;

  /// No description provided for @lyricAllHint.
  ///
  /// In en, this message translates to:
  /// **'Spelling, chorus and slide breaks'**
  String get lyricAllHint;

  /// No description provided for @lyricReviewAllBusy.
  ///
  /// In en, this message translates to:
  /// **'Checking spelling, chorus and slide breaks'**
  String get lyricReviewAllBusy;

  /// No description provided for @lyricReviewBreaksBusy.
  ///
  /// In en, this message translates to:
  /// **'Checking slide breaks'**
  String get lyricReviewBreaksBusy;

  /// No description provided for @lyricReviewWordsBusy.
  ///
  /// In en, this message translates to:
  /// **'Checking spelling and references'**
  String get lyricReviewWordsBusy;

  /// No description provided for @lyricReviewCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel review'**
  String get lyricReviewCancel;

  /// No description provided for @lyricReviewCanceled.
  ///
  /// In en, this message translates to:
  /// **'Review canceled. The lyrics did not change.'**
  String get lyricReviewCanceled;

  /// No description provided for @lyricReviewElapsed.
  ///
  /// In en, this message translates to:
  /// **'{n} s'**
  String lyricReviewElapsed(int n);

  /// No description provided for @lyricReviewNext.
  ///
  /// In en, this message translates to:
  /// **'Next suggestion'**
  String get lyricReviewNext;

  /// No description provided for @lyricReviewRerun.
  ///
  /// In en, this message translates to:
  /// **'Lyrics changed. Refine again for new suggestions.'**
  String get lyricReviewRerun;

  /// No description provided for @lyricReviewApplyBusy.
  ///
  /// In en, this message translates to:
  /// **'Saving slide breaks'**
  String get lyricReviewApplyBusy;

  /// No description provided for @lyricReviewClose.
  ///
  /// In en, this message translates to:
  /// **'Close review'**
  String get lyricReviewClose;

  /// No description provided for @lyricReviewIgnore.
  ///
  /// In en, this message translates to:
  /// **'Keep current slide'**
  String get lyricReviewIgnore;

  /// No description provided for @lyricReviewSaveBusy.
  ///
  /// In en, this message translates to:
  /// **'Saving song'**
  String get lyricReviewSaveBusy;

  /// No description provided for @lyricReviewError.
  ///
  /// In en, this message translates to:
  /// **'Some checks failed. Run the review again.'**
  String get lyricReviewError;

  /// No description provided for @lyricReviewDraft.
  ///
  /// In en, this message translates to:
  /// **'Order for this card'**
  String get lyricReviewDraft;

  /// No description provided for @lyricDraftReady.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 section} other{{n} sections}}'**
  String lyricDraftReady(int n);

  /// No description provided for @lyricDraftGuide.
  ///
  /// In en, this message translates to:
  /// **'Refine the lyrics before saving'**
  String get lyricDraftGuide;

  /// No description provided for @lyricDraftExisting.
  ///
  /// In en, this message translates to:
  /// **'This song is already in the library'**
  String get lyricDraftExisting;

  /// No description provided for @lyricDraftOriginal.
  ///
  /// In en, this message translates to:
  /// **'Restore original lyrics'**
  String get lyricDraftOriginal;

  /// No description provided for @lyricReviewComplete.
  ///
  /// In en, this message translates to:
  /// **'Review complete'**
  String get lyricReviewComplete;

  /// No description provided for @lyricReviewActions.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 change to review} other{{n} changes to review}}'**
  String lyricReviewActions(int n);

  /// No description provided for @lyricReviewWordingDone.
  ///
  /// In en, this message translates to:
  /// **'No word changes suggested'**
  String get lyricReviewWordingDone;

  /// No description provided for @lyricReviewPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous suggestion'**
  String get lyricReviewPrevious;

  /// No description provided for @lyricKeep.
  ///
  /// In en, this message translates to:
  /// **'Keep'**
  String get lyricKeep;

  /// No description provided for @orderPick.
  ///
  /// In en, this message translates to:
  /// **'Choose another order'**
  String get orderPick;

  /// No description provided for @orderForService.
  ///
  /// In en, this message translates to:
  /// **'Song order'**
  String get orderForService;

  /// No description provided for @orderUseLibrary.
  ///
  /// In en, this message translates to:
  /// **'Use library order'**
  String get orderUseLibrary;

  /// No description provided for @orderRepeat.
  ///
  /// In en, this message translates to:
  /// **'Repeat'**
  String get orderRepeat;

  /// No description provided for @orderLivePending.
  ///
  /// In en, this message translates to:
  /// **'Saved. Live still uses the previous order.'**
  String get orderLivePending;

  /// No description provided for @orderKeepLive.
  ///
  /// In en, this message translates to:
  /// **'Show another section before you remove the one on air'**
  String get orderKeepLive;

  /// No description provided for @orderPartsMissing.
  ///
  /// In en, this message translates to:
  /// **'Some parts are missing. Check the order.'**
  String get orderPartsMissing;

  /// No description provided for @libraryAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get libraryAll;

  /// No description provided for @librarySongs.
  ///
  /// In en, this message translates to:
  /// **'Songs'**
  String get librarySongs;

  /// No description provided for @libraryReadings.
  ///
  /// In en, this message translates to:
  /// **'Scripture'**
  String get libraryReadings;

  /// No description provided for @libraryDecks.
  ///
  /// In en, this message translates to:
  /// **'Presentations'**
  String get libraryDecks;

  /// No description provided for @libraryDeckFilter.
  ///
  /// In en, this message translates to:
  /// **'Search titles or slide text'**
  String get libraryDeckFilter;

  /// No description provided for @librarySeeSlides.
  ///
  /// In en, this message translates to:
  /// **'View slides'**
  String get librarySeeSlides;

  /// No description provided for @libraryDeckList.
  ///
  /// In en, this message translates to:
  /// **'Back to presentations'**
  String get libraryDeckList;

  /// No description provided for @libraryDeckAdd.
  ///
  /// In en, this message translates to:
  /// **'Add to rundown…'**
  String get libraryDeckAdd;

  /// No description provided for @libraryUseChanged.
  ///
  /// In en, this message translates to:
  /// **'This card has changed. Check the list again.'**
  String get libraryUseChanged;

  /// No description provided for @libraryLocations.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Used on 1 card} other{Used on {count} cards}}'**
  String libraryLocations(int count);

  /// No description provided for @libraryOpenUse.
  ///
  /// In en, this message translates to:
  /// **'Open {name} in {segment}'**
  String libraryOpenUse(String name, String segment);

  /// No description provided for @libraryAlreadyHere.
  ///
  /// In en, this message translates to:
  /// **'Already in {segment}'**
  String libraryAlreadyHere(String segment);

  /// No description provided for @libraryOtherCollection.
  ///
  /// In en, this message translates to:
  /// **'Found in other collections'**
  String get libraryOtherCollection;

  /// No description provided for @libraryShowMatches.
  ///
  /// In en, this message translates to:
  /// **'Show matches'**
  String get libraryShowMatches;

  /// No description provided for @libraryInCollection.
  ///
  /// In en, this message translates to:
  /// **'No matches in {collection}'**
  String libraryInCollection(String collection);

  /// No description provided for @libraryMedia.
  ///
  /// In en, this message translates to:
  /// **'Images and videos'**
  String get libraryMedia;

  /// No description provided for @libraryAddContent.
  ///
  /// In en, this message translates to:
  /// **'Add content'**
  String get libraryAddContent;

  /// No description provided for @presetCompareScreens.
  ///
  /// In en, this message translates to:
  /// **'Compare screens'**
  String get presetCompareScreens;

  /// No description provided for @presetOneScreen.
  ///
  /// In en, this message translates to:
  /// **'Show one screen'**
  String get presetOneScreen;

  /// No description provided for @presetDetails.
  ///
  /// In en, this message translates to:
  /// **'Layers and styles'**
  String get presetDetails;

  /// No description provided for @presetScope.
  ///
  /// In en, this message translates to:
  /// **'Changes apply to slides that use this preset'**
  String get presetScope;

  /// No description provided for @libraryNoMedia.
  ///
  /// In en, this message translates to:
  /// **'No media found'**
  String get libraryNoMedia;

  /// No description provided for @libraryMediaAtBooth.
  ///
  /// In en, this message translates to:
  /// **'Add a picture or video to the library on the booth computer'**
  String get libraryMediaAtBooth;

  /// No description provided for @libraryDecksAtBooth.
  ///
  /// In en, this message translates to:
  /// **'Import a PDF or PowerPoint file into the library on the booth computer'**
  String get libraryDecksAtBooth;

  /// No description provided for @deckUpload.
  ///
  /// In en, this message translates to:
  /// **'Import presentation'**
  String get deckUpload;

  /// No description provided for @deckPickAnother.
  ///
  /// In en, this message translates to:
  /// **'Replace presentation file'**
  String get deckPickAnother;

  /// No description provided for @deckPickRetry.
  ///
  /// In en, this message translates to:
  /// **'Select presentation'**
  String get deckPickRetry;

  /// No description provided for @deckCardFiles.
  ///
  /// In en, this message translates to:
  /// **'Presentation files'**
  String get deckCardFiles;

  /// No description provided for @deckUnreadable.
  ///
  /// In en, this message translates to:
  /// **'Unreadable'**
  String get deckUnreadable;

  /// No description provided for @deckRetryHint.
  ///
  /// In en, this message translates to:
  /// **'The card keeps its position and title. The previous file stays attached.'**
  String get deckRetryHint;

  /// No description provided for @mediaDrop.
  ///
  /// In en, this message translates to:
  /// **'You can also drop a picture or MP4 video here.\nPictures up to 24 MB, videos up to 512 MB.'**
  String get mediaDrop;

  /// No description provided for @deckDrop.
  ///
  /// In en, this message translates to:
  /// **'You can also drop a PDF or PPTX file here.\nMaximum file size 64 MB.'**
  String get deckDrop;

  /// No description provided for @deckInSegment.
  ///
  /// In en, this message translates to:
  /// **'To upload a PDF or PowerPoint file, open Add content in the destination segment'**
  String get deckInSegment;

  /// No description provided for @deckSending.
  ///
  /// In en, this message translates to:
  /// **'Uploading {progress}%'**
  String deckSending(int progress);

  /// No description provided for @deckScanning.
  ///
  /// In en, this message translates to:
  /// **'Checking the file…'**
  String get deckScanning;

  /// No description provided for @deckArriving.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the booth…'**
  String get deckArriving;

  /// No description provided for @deckPreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing slides…'**
  String get deckPreparing;

  /// No description provided for @deckReady.
  ///
  /// In en, this message translates to:
  /// **'{name} · {count, plural, =1{1 slide ready} other{{count} slides ready}}'**
  String deckReady(String name, int count);

  /// No description provided for @deckInvalid.
  ///
  /// In en, this message translates to:
  /// **'Select a PDF or PPTX file. If PowerPoint import fails, export the presentation as a PDF.'**
  String get deckInvalid;

  /// No description provided for @deckTooLarge.
  ///
  /// In en, this message translates to:
  /// **'Choose a file up to 64 MB'**
  String get deckTooLarge;

  /// No description provided for @deckRejected.
  ///
  /// In en, this message translates to:
  /// **'The booth could not accept this file. Check the file and try again.'**
  String get deckRejected;

  /// No description provided for @deckDelayed.
  ///
  /// In en, this message translates to:
  /// **'Transfer not confirmed. Check the card before you retry.'**
  String get deckDelayed;

  /// No description provided for @deckNotImported.
  ///
  /// In en, this message translates to:
  /// **'The file reached the booth. Open the card to retry the import.'**
  String get deckNotImported;

  /// No description provided for @deckUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Upload service unavailable. Try again later.'**
  String get deckUnavailable;

  /// No description provided for @libraryMissingFile.
  ///
  /// In en, this message translates to:
  /// **'File missing'**
  String get libraryMissingFile;

  /// No description provided for @libraryPicture.
  ///
  /// In en, this message translates to:
  /// **'Image'**
  String get libraryPicture;

  /// No description provided for @libraryVideo.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get libraryVideo;

  /// No description provided for @libraryLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading media…'**
  String get libraryLoading;

  /// No description provided for @librarySearching.
  ///
  /// In en, this message translates to:
  /// **'Searching…'**
  String get librarySearching;

  /// No description provided for @librarySearchFailed.
  ///
  /// In en, this message translates to:
  /// **'Library unavailable. Check the booth connection.'**
  String get librarySearchFailed;

  /// No description provided for @libraryChooseSegment.
  ///
  /// In en, this message translates to:
  /// **'Choose a segment'**
  String get libraryChooseSegment;

  /// No description provided for @libraryAddSegmentFirst.
  ///
  /// In en, this message translates to:
  /// **'Add a segment first'**
  String get libraryAddSegmentFirst;

  /// No description provided for @libraryCollections.
  ///
  /// In en, this message translates to:
  /// **'Collections'**
  String get libraryCollections;

  /// No description provided for @libraryAllCollections.
  ///
  /// In en, this message translates to:
  /// **'All collections'**
  String get libraryAllCollections;

  /// No description provided for @libraryCollection.
  ///
  /// In en, this message translates to:
  /// **'Collection'**
  String get libraryCollection;

  /// No description provided for @libraryNoCollection.
  ///
  /// In en, this message translates to:
  /// **'No collection'**
  String get libraryNoCollection;

  /// No description provided for @libraryNewCollection.
  ///
  /// In en, this message translates to:
  /// **'Create collection'**
  String get libraryNewCollection;

  /// No description provided for @libraryCollectionName.
  ///
  /// In en, this message translates to:
  /// **'Collection name'**
  String get libraryCollectionName;

  /// No description provided for @librarySaveCollection.
  ///
  /// In en, this message translates to:
  /// **'Save collection'**
  String get librarySaveCollection;

  /// No description provided for @libraryCollectionNameError.
  ///
  /// In en, this message translates to:
  /// **'Use 1 to 80 characters'**
  String get libraryCollectionNameError;

  /// No description provided for @libraryCollectionSaveError.
  ///
  /// In en, this message translates to:
  /// **'Could not save the collection. Try again.'**
  String get libraryCollectionSaveError;

  /// No description provided for @practiceTitle.
  ///
  /// In en, this message translates to:
  /// **'Practice'**
  String get practiceTitle;

  /// No description provided for @practiceOffer.
  ///
  /// In en, this message translates to:
  /// **'5-minute practice'**
  String get practiceOffer;

  /// No description provided for @practiceHide.
  ///
  /// In en, this message translates to:
  /// **'Hide the practice'**
  String get practiceHide;

  /// No description provided for @practiceHideTip.
  ///
  /// In en, this message translates to:
  /// **'Hide the practice. Removes this offer from Live on this computer. Practice stays in Help.'**
  String get practiceHideTip;

  /// No description provided for @practiceNoOutput.
  ///
  /// In en, this message translates to:
  /// **'Practice without outputs'**
  String get practiceNoOutput;

  /// No description provided for @practiceClose.
  ///
  /// In en, this message translates to:
  /// **'Close practice'**
  String get practiceClose;

  /// No description provided for @practiceSong.
  ///
  /// In en, this message translates to:
  /// **'A song for practice'**
  String get practiceSong;

  /// No description provided for @practiceVerse1.
  ///
  /// In en, this message translates to:
  /// **'Verse 1'**
  String get practiceVerse1;

  /// No description provided for @practiceVerse2.
  ///
  /// In en, this message translates to:
  /// **'Verse 2'**
  String get practiceVerse2;

  /// No description provided for @practiceChorus.
  ///
  /// In en, this message translates to:
  /// **'Chorus'**
  String get practiceChorus;

  /// No description provided for @practiceLine1.
  ///
  /// In en, this message translates to:
  /// **'A new day begins'**
  String get practiceLine1;

  /// No description provided for @practiceLine2.
  ///
  /// In en, this message translates to:
  /// **'We come together with joy'**
  String get practiceLine2;

  /// No description provided for @practiceLine3.
  ///
  /// In en, this message translates to:
  /// **'We give thanks together'**
  String get practiceLine3;

  /// No description provided for @practiceLine4.
  ///
  /// In en, this message translates to:
  /// **'Your love is with us'**
  String get practiceLine4;

  /// No description provided for @practiceStartHint.
  ///
  /// In en, this message translates to:
  /// **'Press Space, or select Start below'**
  String get practiceStartHint;

  /// No description provided for @practiceJumpHint.
  ///
  /// In en, this message translates to:
  /// **'Select Chorus above the slides'**
  String get practiceJumpHint;

  /// No description provided for @practiceClearHint.
  ///
  /// In en, this message translates to:
  /// **'Press F1, or select Clear all below'**
  String get practiceClearHint;

  /// No description provided for @practiceDoneHint.
  ///
  /// In en, this message translates to:
  /// **'Press Esc to close practice'**
  String get practiceDoneHint;

  /// No description provided for @libraryPickBackground.
  ///
  /// In en, this message translates to:
  /// **'Choose a background for this card'**
  String get libraryPickBackground;

  /// No description provided for @libraryUseBackground.
  ///
  /// In en, this message translates to:
  /// **'Use as background'**
  String get libraryUseBackground;

  /// No description provided for @libraryUseSongBackground.
  ///
  /// In en, this message translates to:
  /// **'Restore default background'**
  String get libraryUseSongBackground;

  /// No description provided for @libraryBackgroundItemMissing.
  ///
  /// In en, this message translates to:
  /// **'Card unavailable. Choose another card.'**
  String get libraryBackgroundItemMissing;

  /// No description provided for @replaceCardBackground.
  ///
  /// In en, this message translates to:
  /// **'Replace background'**
  String get replaceCardBackground;

  /// No description provided for @replaceCardBackgroundFor.
  ///
  /// In en, this message translates to:
  /// **'Replace background on “{name}”'**
  String replaceCardBackgroundFor(String name);

  /// No description provided for @rundownShowList.
  ///
  /// In en, this message translates to:
  /// **'Show list'**
  String get rundownShowList;

  /// No description provided for @rundownShowPictures.
  ///
  /// In en, this message translates to:
  /// **'Show pictures'**
  String get rundownShowPictures;

  /// No description provided for @editSongSaved.
  ///
  /// In en, this message translates to:
  /// **'{name} saved'**
  String editSongSaved(String name);

  /// No description provided for @editNoLyrics.
  ///
  /// In en, this message translates to:
  /// **'Select Refine lyrics to preview slides'**
  String get editNoLyrics;

  /// No description provided for @editBackToShow.
  ///
  /// In en, this message translates to:
  /// **'Back to Live ({shortcut})'**
  String editBackToShow(String shortcut);

  /// No description provided for @planLibraries.
  ///
  /// In en, this message translates to:
  /// **'Libraries'**
  String get planLibraries;

  /// No description provided for @planAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get planAll;

  /// No description provided for @planPlaylists.
  ///
  /// In en, this message translates to:
  /// **'Rundowns'**
  String get planPlaylists;

  /// No description provided for @planSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search titles or lyrics'**
  String get planSearchHint;

  /// No description provided for @planSearchField.
  ///
  /// In en, this message translates to:
  /// **'Library search'**
  String get planSearchField;

  /// No description provided for @planName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get planName;

  /// No description provided for @planLibrary.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get planLibrary;

  /// No description provided for @planFirstLine.
  ///
  /// In en, this message translates to:
  /// **'First line'**
  String get planFirstLine;

  /// No description provided for @planMatchingLine.
  ///
  /// In en, this message translates to:
  /// **'Matching line'**
  String get planMatchingLine;

  /// No description provided for @planSlides.
  ///
  /// In en, this message translates to:
  /// **'Slides'**
  String get planSlides;

  /// No description provided for @planAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get planAdd;

  /// No description provided for @planAddTip.
  ///
  /// In en, this message translates to:
  /// **'Add after selection ({shortcut})'**
  String planAddTip(String shortcut);

  /// No description provided for @planNoMatch.
  ///
  /// In en, this message translates to:
  /// **'No results for “{q}”. Try fewer words.'**
  String planNoMatch(String q);

  /// No description provided for @planFirstOf.
  ///
  /// In en, this message translates to:
  /// **'Showing {n} of {total}. Add a search word to narrow the list.'**
  String planFirstOf(int n, int total);

  /// No description provided for @planAddSection.
  ///
  /// In en, this message translates to:
  /// **'Add segment'**
  String get planAddSection;

  /// No description provided for @planAddNote.
  ///
  /// In en, this message translates to:
  /// **'Add Stage note'**
  String get planAddNote;

  /// No description provided for @planCheck.
  ///
  /// In en, this message translates to:
  /// **'Readiness'**
  String get planCheck;

  /// No description provided for @readyThings.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 thing to check} other{{n} things to check}}'**
  String readyThings(int n);

  /// No description provided for @readyAll.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get readyAll;

  /// No description provided for @readyFileMissing.
  ///
  /// In en, this message translates to:
  /// **'1 {kind, select, video{video} other{image}} missing on {cards} cards'**
  String readyFileMissing(String kind, int cards);

  /// No description provided for @planCheckContentTitle.
  ///
  /// In en, this message translates to:
  /// **'Rundown content'**
  String get planCheckContentTitle;

  /// No description provided for @readyUnchecked.
  ///
  /// In en, this message translates to:
  /// **'Content not checked'**
  String get readyUnchecked;

  /// No description provided for @readyNoScreens.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 card without slides or media} other{{count} cards without slides or media}}'**
  String readyNoScreens(int count);

  /// No description provided for @readyPlaceFile.
  ///
  /// In en, this message translates to:
  /// **'File to place'**
  String get readyPlaceFile;

  /// No description provided for @readyWaitingFile.
  ///
  /// In en, this message translates to:
  /// **'Waiting for a file'**
  String get readyWaitingFile;

  /// No description provided for @readyMissingSong.
  ///
  /// In en, this message translates to:
  /// **'Select a song'**
  String get readyMissingSong;

  /// No description provided for @readyUseSong.
  ///
  /// In en, this message translates to:
  /// **'Use this song'**
  String get readyUseSong;

  /// No description provided for @readyFileAvailable.
  ///
  /// In en, this message translates to:
  /// **'Add “{file}” to the card'**
  String readyFileAvailable(String file);

  /// No description provided for @readyFloor.
  ///
  /// In en, this message translates to:
  /// **'Text does not fit at the minimum size. Split the slide or enlarge the text box.'**
  String get readyFloor;

  /// No description provided for @readyMargin.
  ///
  /// In en, this message translates to:
  /// **'Text extends past the safe area.'**
  String get readyMargin;

  /// No description provided for @readyWrapLine.
  ///
  /// In en, this message translates to:
  /// **'“{line}” wraps to the next line.'**
  String readyWrapLine(String line);

  /// No description provided for @readyContrast.
  ///
  /// In en, this message translates to:
  /// **'The text is hard to read. Change the text color or the background.'**
  String get readyContrast;

  /// No description provided for @readyVideoFrame.
  ///
  /// In en, this message translates to:
  /// **'Video background at {time}'**
  String readyVideoFrame(String time);

  /// No description provided for @readyWrapScreen.
  ///
  /// In en, this message translates to:
  /// **'{screen} · {lines, plural, =1{1 line} other{{lines} lines}}'**
  String readyWrapScreen(String screen, int lines);

  /// No description provided for @planCheckContent.
  ///
  /// In en, this message translates to:
  /// **'Check content'**
  String get planCheckContent;

  /// No description provided for @readinessSystemScore.
  ///
  /// In en, this message translates to:
  /// **'System {score}'**
  String readinessSystemScore(String score);

  /// No description provided for @planNewSection.
  ///
  /// In en, this message translates to:
  /// **'New segment'**
  String get planNewSection;

  /// No description provided for @planSectionField.
  ///
  /// In en, this message translates to:
  /// **'Segment name'**
  String get planSectionField;

  /// No description provided for @planNoteField.
  ///
  /// In en, this message translates to:
  /// **'Stage note'**
  String get planNoteField;

  /// No description provided for @planNoteHint.
  ///
  /// In en, this message translates to:
  /// **'Type a reminder for the stage team'**
  String get planNoteHint;

  /// No description provided for @planItems.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 card} other{{n} cards}}'**
  String planItems(int n);

  /// No description provided for @planHelp.
  ///
  /// In en, this message translates to:
  /// **'{move} Move · Delete Remove · {undo} Undo · Enter Rename segment or edit note · {add} Add result'**
  String planHelp(String move, String undo, String add);

  /// No description provided for @planEmpty.
  ///
  /// In en, this message translates to:
  /// **'Find a song in the library. Select Add or press {shortcut}.'**
  String planEmpty(String shortcut);

  /// No description provided for @planPick.
  ///
  /// In en, this message translates to:
  /// **'Select a result or card to preview its slides'**
  String get planPick;

  /// No description provided for @planArrangement.
  ///
  /// In en, this message translates to:
  /// **'Song order'**
  String get planArrangement;

  /// No description provided for @planArrangementDefault.
  ///
  /// In en, this message translates to:
  /// **'{name} (song default)'**
  String planArrangementDefault(String name);

  /// No description provided for @planEveryGroup.
  ///
  /// In en, this message translates to:
  /// **'Lyric order without repeats'**
  String get planEveryGroup;

  /// No description provided for @planPlays.
  ///
  /// In en, this message translates to:
  /// **'Plays'**
  String get planPlays;

  /// No description provided for @slideSkipped.
  ///
  /// In en, this message translates to:
  /// **'Next skips this slide'**
  String get slideSkipped;

  /// No description provided for @planPlaysTip.
  ///
  /// In en, this message translates to:
  /// **'Next skips disabled slides. This affects every rundown that uses the song.'**
  String get planPlaysTip;

  /// No description provided for @planDrag.
  ///
  /// In en, this message translates to:
  /// **'Drag to move'**
  String get planDrag;

  /// No description provided for @planRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}'**
  String planRemove(String name);

  /// No description provided for @planLiveItem.
  ///
  /// In en, this message translates to:
  /// **'This card is live. Clear it before removing it.'**
  String get planLiveItem;

  /// No description provided for @planChanged.
  ///
  /// In en, this message translates to:
  /// **'The rundown changed. Check the card and try again.'**
  String get planChanged;

  /// No description provided for @planRestoreGone.
  ///
  /// In en, this message translates to:
  /// **'Cannot restore this card. Its segment was deleted.'**
  String get planRestoreGone;

  /// No description provided for @planAlreadyRestored.
  ///
  /// In en, this message translates to:
  /// **'This card is already in the rundown'**
  String get planAlreadyRestored;

  /// No description provided for @planRestored.
  ///
  /// In en, this message translates to:
  /// **'Card restored to {segment}'**
  String planRestored(String segment);

  /// No description provided for @planRemoved.
  ///
  /// In en, this message translates to:
  /// **'{name} removed. {shortcut} brings it back.'**
  String planRemoved(String name, String shortcut);

  /// No description provided for @planAdded.
  ///
  /// In en, this message translates to:
  /// **'{name} added to the rundown'**
  String planAdded(String name);

  /// No description provided for @planChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking slides…'**
  String get planChecking;

  /// No description provided for @planCheckingFiles.
  ///
  /// In en, this message translates to:
  /// **'Checking files and library…'**
  String get planCheckingFiles;

  /// No description provided for @planFilesClear.
  ///
  /// In en, this message translates to:
  /// **'Files and library items found'**
  String get planFilesClear;

  /// No description provided for @planCheckNoSlides.
  ///
  /// In en, this message translates to:
  /// **'No slides'**
  String get planCheckNoSlides;

  /// No description provided for @planCheckOk.
  ///
  /// In en, this message translates to:
  /// **'{slides, plural, =1{1 slide} other{{slides} slides}} checked. No content issues found.'**
  String planCheckOk(int slides);

  /// No description provided for @planCheckSummary.
  ///
  /// In en, this message translates to:
  /// **'{slides, plural, =1{1 slide} other{{slides} slides}} checked in {seconds} s'**
  String planCheckSummary(int slides, String seconds);

  /// No description provided for @planCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'Rundown check failed'**
  String get planCheckFailed;

  /// No description provided for @planCheckNoReply.
  ///
  /// In en, this message translates to:
  /// **'No response from the booth'**
  String get planCheckNoReply;

  /// No description provided for @planCheckBusy.
  ///
  /// In en, this message translates to:
  /// **'Another check is in progress'**
  String get planCheckBusy;

  /// No description provided for @planCheckOld.
  ///
  /// In en, this message translates to:
  /// **'Rundown changed. Check again.'**
  String get planCheckOld;

  /// No description provided for @planReadinessCount.
  ///
  /// In en, this message translates to:
  /// **'{clear} of {total, plural, =1{1 card} other{{total} cards}} ready'**
  String planReadinessCount(int clear, int total);

  /// No description provided for @planReadinessBlocked.
  ///
  /// In en, this message translates to:
  /// **'{count} to fix'**
  String planReadinessBlocked(int count);

  /// No description provided for @planReadinessReview.
  ///
  /// In en, this message translates to:
  /// **'{count} to review'**
  String planReadinessReview(int count);

  /// No description provided for @planReadinessPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous check'**
  String get planReadinessPrevious;

  /// No description provided for @planReadinessUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Rundown status unavailable'**
  String get planReadinessUnavailable;

  /// No description provided for @planScoreLabel.
  ///
  /// In en, this message translates to:
  /// **'Content'**
  String get planScoreLabel;

  /// No description provided for @planReadinessScore.
  ///
  /// In en, this message translates to:
  /// **'Readiness score {score} out of 100'**
  String planReadinessScore(int score);

  /// No description provided for @planReadinessScoreHelp.
  ///
  /// In en, this message translates to:
  /// **'Ready cards earn full points and cards for review earn half. Cards with errors earn none.'**
  String get planReadinessScoreHelp;

  /// No description provided for @planFindMediaReview.
  ///
  /// In en, this message translates to:
  /// **'Check the lyrics against the new background'**
  String get planFindMediaReview;

  /// No description provided for @planRecheck.
  ///
  /// In en, this message translates to:
  /// **'Check again'**
  String get planRecheck;

  /// No description provided for @planFindFile.
  ///
  /// In en, this message translates to:
  /// **'Find file…'**
  String get planFindFile;

  /// No description provided for @planFindItemMedia.
  ///
  /// In en, this message translates to:
  /// **'The booth computer can’t find “{file}”. Check the file location.'**
  String planFindItemMedia(String file);

  /// No description provided for @planFindItemMediaSame.
  ///
  /// In en, this message translates to:
  /// **'The booth computer can’t find this file. Check its location.'**
  String get planFindItemMediaSame;

  /// No description provided for @planFindFileFor.
  ///
  /// In en, this message translates to:
  /// **'Find a file for {name}'**
  String planFindFileFor(String name);

  /// No description provided for @planFileRepaired.
  ///
  /// In en, this message translates to:
  /// **'File updated for {name}'**
  String planFileRepaired(String name);

  /// No description provided for @planNdiReady.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 screen has a receiver} other{{count} screens have receivers}}'**
  String planNdiReady(int count);

  /// No description provided for @planNdiMissing.
  ///
  /// In en, this message translates to:
  /// **'Not connected to a screen: {screens}.'**
  String planNdiMissing(String screens);

  /// No description provided for @planNdiUnknown.
  ///
  /// In en, this message translates to:
  /// **'Receiver status is unavailable.'**
  String get planNdiUnknown;

  /// No description provided for @planSlide.
  ///
  /// In en, this message translates to:
  /// **'Slide {n}'**
  String planSlide(int n);

  /// No description provided for @planFindWrap.
  ///
  /// In en, this message translates to:
  /// **'“{line}” wraps to the next line on {screen}. This slide shows {lines} lines.'**
  String planFindWrap(String line, String screen, int lines);

  /// No description provided for @planFindSafe.
  ///
  /// In en, this message translates to:
  /// **'Text extends {px} px outside the safe area on {screen}. Edges can be cut off.'**
  String planFindSafe(int px, String screen);

  /// No description provided for @planFindMask.
  ///
  /// In en, this message translates to:
  /// **'{prop} covers {percent}% of the text on the LED wall.'**
  String planFindMask(int percent, String prop);

  /// No description provided for @planFindContrast.
  ///
  /// In en, this message translates to:
  /// **'Text contrast is {lc}. Large text needs at least {min}.'**
  String planFindContrast(int lc, int min);

  /// No description provided for @planFindContrastAt.
  ///
  /// In en, this message translates to:
  /// **'At {time}, text contrast is {lc}. Large text needs at least {min}.'**
  String planFindContrastAt(int lc, String time, int min);

  /// No description provided for @planFindMedia.
  ///
  /// In en, this message translates to:
  /// **'The booth computer cannot find “{file}”. The slide plays without it.'**
  String planFindMedia(String file);

  /// No description provided for @planFindMediaList.
  ///
  /// In en, this message translates to:
  /// **'The booth computer cannot find these files. The slides play without them.'**
  String get planFindMediaList;

  /// No description provided for @planFindFont.
  ///
  /// In en, this message translates to:
  /// **'{font} is missing. The app uses another font and skips the line and contrast checks.'**
  String planFindFont(String font);

  /// No description provided for @planFindStageScreen.
  ///
  /// In en, this message translates to:
  /// **'Output missing. Stage layout “{layout}” shows {screen} instead.'**
  String planFindStageScreen(String layout, String screen);

  /// No description provided for @planFindStageScreenNone.
  ///
  /// In en, this message translates to:
  /// **'Output missing. This area on Stage layout “{layout}” stays blank.'**
  String planFindStageScreenNone(String layout);

  /// No description provided for @planFindSpelling.
  ///
  /// In en, this message translates to:
  /// **'“{before}” may be “{after}”.'**
  String planFindSpelling(String before, String after);

  /// No description provided for @planFindSpellingUnsure.
  ///
  /// In en, this message translates to:
  /// **'Check how “{text}” is written.'**
  String planFindSpellingUnsure(String text);

  /// No description provided for @planFindPronoun.
  ///
  /// In en, this message translates to:
  /// **'A word for God: “{before}” is written “{after}” in the church’s rules.'**
  String planFindPronoun(String before, String after);

  /// No description provided for @planFindScripture.
  ///
  /// In en, this message translates to:
  /// **'The verse differs from {bible}.'**
  String planFindScripture(String bible);

  /// No description provided for @planFindMissing.
  ///
  /// In en, this message translates to:
  /// **'“{name}” is not in the library. Next skips it.'**
  String planFindMissing(String name);

  /// No description provided for @planFindEmpty.
  ///
  /// In en, this message translates to:
  /// **'“{name}” has no enabled slides. Next skips it.'**
  String planFindEmpty(String name);

  /// No description provided for @helpTitle.
  ///
  /// In en, this message translates to:
  /// **'Help'**
  String get helpTitle;

  /// No description provided for @helpEmergency.
  ///
  /// In en, this message translates to:
  /// **'Emergency'**
  String get helpEmergency;

  /// No description provided for @helpAsk.
  ///
  /// In en, this message translates to:
  /// **'Ask'**
  String get helpAsk;

  /// No description provided for @helpGuide.
  ///
  /// In en, this message translates to:
  /// **'Guide'**
  String get helpGuide;

  /// No description provided for @helpRun.
  ///
  /// In en, this message translates to:
  /// **'Run'**
  String get helpRun;

  /// No description provided for @helpCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get helpCancel;

  /// No description provided for @helpNew.
  ///
  /// In en, this message translates to:
  /// **'New conversation'**
  String get helpNew;

  /// No description provided for @helpClose.
  ///
  /// In en, this message translates to:
  /// **'Press Esc to close Help. The output controls stay active.'**
  String get helpClose;

  /// No description provided for @helpEscCancel.
  ///
  /// In en, this message translates to:
  /// **'Press Esc to cancel the fix. Press Esc again to close Help.'**
  String get helpEscCancel;

  /// No description provided for @helpOutputKeys.
  ///
  /// In en, this message translates to:
  /// **'F1–F6 · Output controls'**
  String get helpOutputKeys;

  /// No description provided for @helpAskField.
  ///
  /// In en, this message translates to:
  /// **'Question'**
  String get helpAskField;

  /// No description provided for @helpAskHint.
  ///
  /// In en, this message translates to:
  /// **'Ask in English or Indonesian'**
  String get helpAskHint;

  /// No description provided for @helpAskIntro.
  ///
  /// In en, this message translates to:
  /// **'The assistant uses the guide and the live show. Only Run can apply a proposed change.'**
  String get helpAskIntro;

  /// No description provided for @helpSuggest1.
  ///
  /// In en, this message translates to:
  /// **'How do I put a Bible verse on screen?'**
  String get helpSuggest1;

  /// No description provided for @helpSuggest2.
  ///
  /// In en, this message translates to:
  /// **'How do I undo a clear?'**
  String get helpSuggest2;

  /// No description provided for @helpSuggest3.
  ///
  /// In en, this message translates to:
  /// **'How do I send a Stage message?'**
  String get helpSuggest3;

  /// No description provided for @helpSuggest4.
  ///
  /// In en, this message translates to:
  /// **'What do the red and green frames mean?'**
  String get helpSuggest4;

  /// No description provided for @helpWriting.
  ///
  /// In en, this message translates to:
  /// **'Writing the answer…'**
  String get helpWriting;

  /// No description provided for @helpRewriting.
  ///
  /// In en, this message translates to:
  /// **'Checking the answer…'**
  String get helpRewriting;

  /// No description provided for @helpNoKeyMac.
  ///
  /// In en, this message translates to:
  /// **'The assistant needs an Anthropic key. Ask an administrator to save it in Keychain Access with the name myPresenter and the account anthropic.'**
  String get helpNoKeyMac;

  /// No description provided for @helpNoKey.
  ///
  /// In en, this message translates to:
  /// **'The assistant needs an Anthropic key. Ask an administrator to add “myPresenter/anthropic” in Windows Credential Manager.'**
  String get helpNoKey;

  /// No description provided for @helpOffline.
  ///
  /// In en, this message translates to:
  /// **'The assistant is offline. You can still use the guide.'**
  String get helpOffline;

  /// No description provided for @helpRateLimited.
  ///
  /// In en, this message translates to:
  /// **'This computer reached the limit of 20 questions per minute. Wait a minute and try again.'**
  String get helpRateLimited;

  /// No description provided for @helpBusy.
  ///
  /// In en, this message translates to:
  /// **'The assistant is busy. Ask again in a moment.'**
  String get helpBusy;

  /// No description provided for @helpKeyRejected.
  ///
  /// In en, this message translates to:
  /// **'Anthropic rejected the key. Ask an administrator to check it.'**
  String get helpKeyRejected;

  /// No description provided for @helpFailed.
  ///
  /// In en, this message translates to:
  /// **'The assistant could not answer. Ask again, or read the guide.'**
  String get helpFailed;

  /// No description provided for @helpCoreLost.
  ///
  /// In en, this message translates to:
  /// **'The core isn’t responding. Use the guide while the assistant is offline.'**
  String get helpCoreLost;

  /// No description provided for @helpProposal.
  ///
  /// In en, this message translates to:
  /// **'Proposed changes'**
  String get helpProposal;

  /// No description provided for @helpProposalNote.
  ///
  /// In en, this message translates to:
  /// **'Select Run to apply these changes'**
  String get helpProposalNote;

  /// No description provided for @helpRestart.
  ///
  /// In en, this message translates to:
  /// **'Applies when myPresenter starts again'**
  String get helpRestart;

  /// No description provided for @helpConfirmRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove this card from the rundown?'**
  String get helpConfirmRemove;

  /// No description provided for @helpRemoveAnyway.
  ///
  /// In en, this message translates to:
  /// **'Remove card'**
  String get helpRemoveAnyway;

  /// No description provided for @helpBlocked.
  ///
  /// In en, this message translates to:
  /// **'Complete the confirmation in Edit first'**
  String get helpBlocked;

  /// No description provided for @helpReplaced.
  ///
  /// In en, this message translates to:
  /// **'A newer proposal replaced this one'**
  String get helpReplaced;

  /// No description provided for @helpSettingChanged.
  ///
  /// In en, this message translates to:
  /// **'The audio setting changed. Ask for a new proposal.'**
  String get helpSettingChanged;

  /// No description provided for @helpCancelled.
  ///
  /// In en, this message translates to:
  /// **'Canceled. Nothing changed.'**
  String get helpCancelled;

  /// No description provided for @helpRan.
  ///
  /// In en, this message translates to:
  /// **'Done: {what}'**
  String helpRan(String what);

  /// No description provided for @helpNotDone.
  ///
  /// In en, this message translates to:
  /// **'Not done: {why}'**
  String helpNotDone(String why);

  /// No description provided for @helpActSetLook.
  ///
  /// In en, this message translates to:
  /// **'Apply preset {name}. The screens change immediately.'**
  String helpActSetLook(String name);

  /// No description provided for @helpActStage.
  ///
  /// In en, this message translates to:
  /// **'Set {screen} to layout {name}. Stage changes immediately.'**
  String helpActStage(String screen, String name);

  /// No description provided for @helpActScripture.
  ///
  /// In en, this message translates to:
  /// **'Add {name} after the live card. Screens stay unchanged.'**
  String helpActScripture(String name);

  /// No description provided for @helpActAdd.
  ///
  /// In en, this message translates to:
  /// **'Add {name} to the rundown at position {n}'**
  String helpActAdd(String name, int n);

  /// No description provided for @helpActMove.
  ///
  /// In en, this message translates to:
  /// **'Move {name} to position {n} in the rundown'**
  String helpActMove(String name, int n);

  /// No description provided for @helpActRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove {name} from the rundown'**
  String helpActRemove(String name);

  /// No description provided for @helpActAccept.
  ///
  /// In en, this message translates to:
  /// **'Change “{before}” to “{after}” in {name}'**
  String helpActAccept(String before, String after, String name);

  /// No description provided for @helpActReject.
  ///
  /// In en, this message translates to:
  /// **'Keep “{before}” as typed in {name}'**
  String helpActReject(String before, String name);

  /// No description provided for @helpActText.
  ///
  /// In en, this message translates to:
  /// **'Change slide {n} of {name} to “{text}”'**
  String helpActText(int n, String name, String text);

  /// No description provided for @helpActSetting.
  ///
  /// In en, this message translates to:
  /// **'Change {setting} from {before} to {after}'**
  String helpActSetting(String setting, String before, String after);

  /// No description provided for @helpActStartTimer.
  ///
  /// In en, this message translates to:
  /// **'Start timer {name}'**
  String helpActStartTimer(String name);

  /// No description provided for @helpActResetTimer.
  ///
  /// In en, this message translates to:
  /// **'Reset timer {name}'**
  String helpActResetTimer(String name);

  /// No description provided for @helpActMessage.
  ///
  /// In en, this message translates to:
  /// **'Show “{text}” on Stage'**
  String helpActMessage(String text);

  /// No description provided for @helpActShowSlide.
  ///
  /// In en, this message translates to:
  /// **'Show slide {n} of {name} again'**
  String helpActShowSlide(int n, String name);

  /// No description provided for @helpActUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo the last clear. {name} starts again from its beginning.'**
  String helpActUndo(String name);

  /// No description provided for @helpActPrevious.
  ///
  /// In en, this message translates to:
  /// **'Show the previous slide · {n} of {name}'**
  String helpActPrevious(int n, String name);

  /// No description provided for @helpSetGain.
  ///
  /// In en, this message translates to:
  /// **'the output level (dB)'**
  String get helpSetGain;

  /// No description provided for @helpSetDelay.
  ///
  /// In en, this message translates to:
  /// **'the sound delay (ms)'**
  String get helpSetDelay;

  /// No description provided for @helpSetOutput.
  ///
  /// In en, this message translates to:
  /// **'the audio device'**
  String get helpSetOutput;

  /// No description provided for @helpSetNdi.
  ///
  /// In en, this message translates to:
  /// **'audio on all NDI outputs'**
  String get helpSetNdi;

  /// No description provided for @helpEmergencyIntro.
  ///
  /// In en, this message translates to:
  /// **'What’s wrong?'**
  String get helpEmergencyIntro;

  /// No description provided for @helpOtherSymptoms.
  ///
  /// In en, this message translates to:
  /// **'Other problems'**
  String get helpOtherSymptoms;

  /// No description provided for @helpSymBlack.
  ///
  /// In en, this message translates to:
  /// **'Blank or black screen'**
  String get helpSymBlack;

  /// No description provided for @helpSymLyrics.
  ///
  /// In en, this message translates to:
  /// **'No lyrics on LED or YouTube'**
  String get helpSymLyrics;

  /// No description provided for @helpSymSound.
  ///
  /// In en, this message translates to:
  /// **'No sound'**
  String get helpSymSound;

  /// No description provided for @helpSymWrong.
  ///
  /// In en, this message translates to:
  /// **'Wrong slide on air'**
  String get helpSymWrong;

  /// No description provided for @helpSymStage.
  ///
  /// In en, this message translates to:
  /// **'Stage is blank'**
  String get helpSymStage;

  /// No description provided for @helpSymFrozen.
  ///
  /// In en, this message translates to:
  /// **'The app does not respond'**
  String get helpSymFrozen;

  /// No description provided for @helpSymOther.
  ///
  /// In en, this message translates to:
  /// **'Describe another problem'**
  String get helpSymOther;

  /// No description provided for @helpWebBooth.
  ///
  /// In en, this message translates to:
  /// **'For a check or a suggested fix, press F9 in the booth app'**
  String get helpWebBooth;

  /// No description provided for @helpWebBlack.
  ///
  /// In en, this message translates to:
  /// **'Check the Live slide and the image below the output name. A crossed-out eye means the image is hidden.'**
  String get helpWebBlack;

  /// No description provided for @helpWebLyrics.
  ///
  /// In en, this message translates to:
  /// **'In Live, open Display. To check the lyrics, select the Preview icon beside the preset name. A click on the name changes the screens immediately.'**
  String get helpWebLyrics;

  /// No description provided for @helpWebSound.
  ///
  /// In en, this message translates to:
  /// **'When audio plays, open Audio below the slides to check the track and audio device. If you have a music list, select a track in Live tools → Audio.'**
  String get helpWebSound;

  /// No description provided for @helpWebWrong.
  ///
  /// In en, this message translates to:
  /// **'Press Esc to close Help. In Live, select the card in the rundown. Click the correct slide. If the first click only cues the slide, click it again to show it.'**
  String get helpWebWrong;

  /// No description provided for @helpWebStage.
  ///
  /// In en, this message translates to:
  /// **'In Live, check the Stage picture. If the picture is correct, ask the booth operator to check the monitor input.'**
  String get helpWebStage;

  /// No description provided for @helpWebFrozen.
  ///
  /// In en, this message translates to:
  /// **'Check the connection to the booth. Wait for the current slide to appear before you send another command.'**
  String get helpWebFrozen;

  /// No description provided for @helpWebHidden.
  ///
  /// In en, this message translates to:
  /// **'The picture is hidden on {screens}. Check the current slide before you use the eye to show it.'**
  String helpWebHidden(String screens);

  /// No description provided for @helpDescribeField.
  ///
  /// In en, this message translates to:
  /// **'Problem'**
  String get helpDescribeField;

  /// No description provided for @helpChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking the show…'**
  String get helpChecking;

  /// No description provided for @helpLooking.
  ///
  /// In en, this message translates to:
  /// **'Looking for the cause…'**
  String get helpLooking;

  /// No description provided for @helpNoCause.
  ///
  /// In en, this message translates to:
  /// **'No cause found'**
  String get helpNoCause;

  /// No description provided for @helpPerson.
  ///
  /// In en, this message translates to:
  /// **'Ask the booth operator for help'**
  String get helpPerson;

  /// No description provided for @helpFixed.
  ///
  /// In en, this message translates to:
  /// **'Fixed. {what}'**
  String helpFixed(String what);

  /// No description provided for @helpStill.
  ///
  /// In en, this message translates to:
  /// **'The problem persists. Check the output again.'**
  String get helpStill;

  /// No description provided for @helpFixChanged.
  ///
  /// In en, this message translates to:
  /// **'The show changed. Select the problem again to check the new state.'**
  String get helpFixChanged;

  /// No description provided for @helpOkSlide.
  ///
  /// In en, this message translates to:
  /// **'The slide is on air again.'**
  String get helpOkSlide;

  /// No description provided for @helpOkLook.
  ///
  /// In en, this message translates to:
  /// **'The screens show slides again.'**
  String get helpOkLook;

  /// No description provided for @helpOkSound.
  ///
  /// In en, this message translates to:
  /// **'Sound plays: the meter shows {db} dB.'**
  String helpOkSound(int db);

  /// No description provided for @helpNoSoundYet.
  ///
  /// In en, this message translates to:
  /// **'The meter shows no sound yet. Check the mixer and the cable.'**
  String get helpNoSoundYet;

  /// No description provided for @helpOkStage.
  ///
  /// In en, this message translates to:
  /// **'Stage shows {name}.'**
  String helpOkStage(String name);

  /// No description provided for @helpOkGeneric.
  ///
  /// In en, this message translates to:
  /// **'No further issues found.'**
  String get helpOkGeneric;

  /// No description provided for @helpCoreAnswers.
  ///
  /// In en, this message translates to:
  /// **'The core answers in {ms} ms. myPresenter responds.'**
  String helpCoreAnswers(int ms);

  /// No description provided for @helpAskAssistant.
  ///
  /// In en, this message translates to:
  /// **'Ask the assistant'**
  String get helpAskAssistant;

  /// No description provided for @helpCauseCleared.
  ///
  /// In en, this message translates to:
  /// **'Slide cleared (F2) · {name}, slide {n}'**
  String helpCauseCleared(String name, int n);

  /// No description provided for @helpCauseNothing.
  ///
  /// In en, this message translates to:
  /// **'Nothing is on air. Space shows the next slide.'**
  String get helpCauseNothing;

  /// No description provided for @helpCauseLook.
  ///
  /// In en, this message translates to:
  /// **'Preset {name} hides slides on {screens}.'**
  String helpCauseLook(String name, String screens);

  /// No description provided for @helpCauseReceiver.
  ///
  /// In en, this message translates to:
  /// **'{name} is not connected to a screen yet. Check the input in vMix.'**
  String helpCauseReceiver(String name);

  /// No description provided for @helpCauseNoDevice.
  ///
  /// In en, this message translates to:
  /// **'No audio device selected. Choose one in Settings.'**
  String get helpCauseNoDevice;

  /// No description provided for @helpCauseDevice.
  ///
  /// In en, this message translates to:
  /// **'{name} is not connected. Connect it again.'**
  String helpCauseDevice(String name);

  /// No description provided for @helpCauseGain.
  ///
  /// In en, this message translates to:
  /// **'The output level is {db} dB. That is too low to hear.'**
  String helpCauseGain(int db);

  /// No description provided for @helpCauseAudioCleared.
  ///
  /// In en, this message translates to:
  /// **'The last clear stopped {name}.'**
  String helpCauseAudioCleared(String name);

  /// No description provided for @helpCauseNothingSounding.
  ///
  /// In en, this message translates to:
  /// **'No track and no video sound is on air.'**
  String get helpCauseNothingSounding;

  /// No description provided for @helpCauseOnAir.
  ///
  /// In en, this message translates to:
  /// **'On air: {name}, slide {n}: “{line}”.'**
  String helpCauseOnAir(String name, int n, String line);

  /// No description provided for @helpCauseStageEmpty.
  ///
  /// In en, this message translates to:
  /// **'The layout {name} on {screen} is empty.'**
  String helpCauseStageEmpty(String screen, String name);

  /// No description provided for @helpCauseNoStage.
  ///
  /// In en, this message translates to:
  /// **'No Stage output configured. Add one in Outputs.'**
  String get helpCauseNoStage;

  /// No description provided for @helpCauseLayoutCleared.
  ///
  /// In en, this message translates to:
  /// **'{screen} shows no layout.'**
  String helpCauseLayoutCleared(String screen);

  /// No description provided for @helpGuideSearch.
  ///
  /// In en, this message translates to:
  /// **'Search the guide'**
  String get helpGuideSearch;

  /// No description provided for @helpGuideField.
  ///
  /// In en, this message translates to:
  /// **'Guide search'**
  String get helpGuideField;

  /// No description provided for @helpGuideNone.
  ///
  /// In en, this message translates to:
  /// **'No results for “{q}”. Try fewer words.'**
  String helpGuideNone(String q);

  /// No description provided for @helpActAutoLook.
  ///
  /// In en, this message translates to:
  /// **'Follow slide presets again with {name}. Screens change immediately.'**
  String helpActAutoLook(String name);

  /// No description provided for @helpActAutoStage.
  ///
  /// In en, this message translates to:
  /// **'Set {screen} to automatic layout {name}. Stage changes immediately.'**
  String helpActAutoStage(String screen, String name);

  /// No description provided for @planImport.
  ///
  /// In en, this message translates to:
  /// **'Import presentation…'**
  String get planImport;

  /// No description provided for @planImportTitle.
  ///
  /// In en, this message translates to:
  /// **'Import PDF or PowerPoint'**
  String get planImportTitle;

  /// No description provided for @planImportDestination.
  ///
  /// In en, this message translates to:
  /// **'Import saves the slides in Library › Presentations. The screens do not change.'**
  String get planImportDestination;

  /// No description provided for @planImportFile.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get planImportFile;

  /// No description provided for @planImportFileHint.
  ///
  /// In en, this message translates to:
  /// **'PDF or PowerPoint file path'**
  String get planImportFileHint;

  /// No description provided for @planImportChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose…'**
  String get planImportChoose;

  /// No description provided for @planImportLibrary.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get planImportLibrary;

  /// No description provided for @planImportGo.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get planImportGo;

  /// No description provided for @planImportClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get planImportClose;

  /// No description provided for @planImporting.
  ///
  /// In en, this message translates to:
  /// **'Importing slides…'**
  String get planImporting;

  /// No description provided for @pptxSteps.
  ///
  /// In en, this message translates to:
  /// **'{pages} slides · {steps} animation clicks · {transitions} transitions'**
  String pptxSteps(int pages, int steps, int transitions);

  /// No description provided for @pptxReviewEffects.
  ///
  /// In en, this message translates to:
  /// **'Check the layout and effects on slides {pages}. Some effects can look different.'**
  String pptxReviewEffects(String pages);

  /// No description provided for @pptxEditor.
  ///
  /// In en, this message translates to:
  /// **'Edit PowerPoint'**
  String get pptxEditor;

  /// No description provided for @pptxText.
  ///
  /// In en, this message translates to:
  /// **'Text and fonts'**
  String get pptxText;

  /// No description provided for @pptxOutput.
  ///
  /// In en, this message translates to:
  /// **'Motion and output'**
  String get pptxOutput;

  /// No description provided for @pptxAlpha.
  ///
  /// In en, this message translates to:
  /// **'Transparent background on alpha outputs'**
  String get pptxAlpha;

  /// No description provided for @pptxAudience.
  ///
  /// In en, this message translates to:
  /// **'The audience and stage keep the full slide.'**
  String get pptxAudience;

  /// No description provided for @pptxFade.
  ///
  /// In en, this message translates to:
  /// **'Fade'**
  String get pptxFade;

  /// No description provided for @pptxWipe.
  ///
  /// In en, this message translates to:
  /// **'Wipe'**
  String get pptxWipe;

  /// No description provided for @pptxPush.
  ///
  /// In en, this message translates to:
  /// **'Push'**
  String get pptxPush;

  /// No description provided for @pptxSplit.
  ///
  /// In en, this message translates to:
  /// **'Split'**
  String get pptxSplit;

  /// No description provided for @pptxCircle.
  ///
  /// In en, this message translates to:
  /// **'Circle'**
  String get pptxCircle;

  /// No description provided for @pptxBlinds.
  ///
  /// In en, this message translates to:
  /// **'Blinds'**
  String get pptxBlinds;

  /// No description provided for @pptxKeep.
  ///
  /// In en, this message translates to:
  /// **'From PowerPoint'**
  String get pptxKeep;

  /// No description provided for @pptxTransition.
  ///
  /// In en, this message translates to:
  /// **'Slide transition'**
  String get pptxTransition;

  /// No description provided for @pptxBuild.
  ///
  /// In en, this message translates to:
  /// **'Entrance and exit effects'**
  String get pptxBuild;

  /// No description provided for @pptxFormat.
  ///
  /// In en, this message translates to:
  /// **'Format object'**
  String get pptxFormat;

  /// No description provided for @pptxAddRectangle.
  ///
  /// In en, this message translates to:
  /// **'Add rectangle'**
  String get pptxAddRectangle;

  /// No description provided for @pptxEditWords.
  ///
  /// In en, this message translates to:
  /// **'Edit text'**
  String get pptxEditWords;

  /// No description provided for @pptxMissingMedia.
  ///
  /// In en, this message translates to:
  /// **'Media unavailable. Embed the file in PowerPoint or insert it as a separate card.'**
  String get pptxMissingMedia;

  /// No description provided for @pptxMissingObject.
  ///
  /// In en, this message translates to:
  /// **'An object could not be shown. Check the source or use a PDF for this slide.'**
  String get pptxMissingObject;

  /// No description provided for @pptxDiagram.
  ///
  /// In en, this message translates to:
  /// **'Check the labels and values. The diagram uses a simplified layout.'**
  String get pptxDiagram;

  /// No description provided for @pptxMixed.
  ///
  /// In en, this message translates to:
  /// **'Check line breaks and formatting in this text box.'**
  String get pptxMixed;

  /// No description provided for @pptxMotionCheck.
  ///
  /// In en, this message translates to:
  /// **'Rehearse the steps. Some effects use simpler timing.'**
  String get pptxMotionCheck;

  /// No description provided for @pptxVideoCount.
  ///
  /// In en, this message translates to:
  /// **'{videos,plural, =1{1 video} other{{videos} videos}}'**
  String pptxVideoCount(int videos);

  /// No description provided for @pptxAudioCount.
  ///
  /// In en, this message translates to:
  /// **'{audio,plural, =1{1 audio clip} other{{audio} audio clips}}'**
  String pptxAudioCount(int audio);

  /// No description provided for @pptxEmbeddedHint.
  ///
  /// In en, this message translates to:
  /// **'Use Next for clips that require a click.'**
  String get pptxEmbeddedHint;

  /// No description provided for @pptxLayout.
  ///
  /// In en, this message translates to:
  /// **'Layout'**
  String get pptxLayout;

  /// No description provided for @pptxObject.
  ///
  /// In en, this message translates to:
  /// **'Object'**
  String get pptxObject;

  /// No description provided for @pptxChoose.
  ///
  /// In en, this message translates to:
  /// **'Select an object'**
  String get pptxChoose;

  /// No description provided for @pptxSelect.
  ///
  /// In en, this message translates to:
  /// **'Select an object on the slide or in the list.'**
  String get pptxSelect;

  /// No description provided for @pptxMove.
  ///
  /// In en, this message translates to:
  /// **'Drag an object to move it. Drag a handle to resize it.'**
  String get pptxMove;

  /// No description provided for @pptxKeys.
  ///
  /// In en, this message translates to:
  /// **'Arrows move 1 px. Shift moves 10 px. Ctrl + arrows resize.'**
  String get pptxKeys;

  /// No description provided for @pptxLinked.
  ///
  /// In en, this message translates to:
  /// **'Keep proportions'**
  String get pptxLinked;

  /// No description provided for @pptxRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore position and size'**
  String get pptxRestore;

  /// No description provided for @pptxShape.
  ///
  /// In en, this message translates to:
  /// **'Shape'**
  String get pptxShape;

  /// No description provided for @pptxEmpty.
  ///
  /// In en, this message translates to:
  /// **'No editable objects on this slide.'**
  String get pptxEmpty;

  /// No description provided for @pptxFailed.
  ///
  /// In en, this message translates to:
  /// **'Cannot open the objects on this slide. Check the file and try again.'**
  String get pptxFailed;

  /// No description provided for @pptxType.
  ///
  /// In en, this message translates to:
  /// **'Type text'**
  String get pptxType;

  /// No description provided for @pptxLight.
  ///
  /// In en, this message translates to:
  /// **'White'**
  String get pptxLight;

  /// No description provided for @pptxDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get pptxDark;

  /// No description provided for @pptxDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete object'**
  String get pptxDelete;

  /// No description provided for @pptxProtected.
  ///
  /// In en, this message translates to:
  /// **'This object is linked to other elements. You cannot delete it here.'**
  String get pptxProtected;

  /// No description provided for @pptxEnterBox.
  ///
  /// In en, this message translates to:
  /// **'Enter text or delete the empty text box on slide {page}.'**
  String pptxEnterBox(int page);

  /// No description provided for @pptxWrite.
  ///
  /// In en, this message translates to:
  /// **'Cannot save. Close PowerPoint and check file permissions.'**
  String get pptxWrite;

  /// No description provided for @pptxSessionChanged.
  ///
  /// In en, this message translates to:
  /// **'The booth session changed. Copy your edits before you reopen the file.'**
  String get pptxSessionChanged;

  /// No description provided for @pptxChanged.
  ///
  /// In en, this message translates to:
  /// **'The file changed outside the editor. Open the latest version to edit it.'**
  String get pptxChanged;

  /// No description provided for @pptxUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Cannot save this change safely. Undo the last change.'**
  String get pptxUnsupported;

  /// No description provided for @pptxConflict.
  ///
  /// In en, this message translates to:
  /// **'Saved at the booth. The myPlan file changed. Check the latest attachment.'**
  String get pptxConflict;

  /// No description provided for @pptxPending.
  ///
  /// In en, this message translates to:
  /// **'Saved at the booth. Waiting for myPlan to confirm.'**
  String get pptxPending;

  /// No description provided for @pptxLegacy.
  ///
  /// In en, this message translates to:
  /// **'Saved to this card. The live slide stays the same.'**
  String get pptxLegacy;

  /// No description provided for @pptxDraft.
  ///
  /// In en, this message translates to:
  /// **'Edits update the PPTX in all sessions that use it. The live slide stays the same.'**
  String get pptxDraft;

  /// No description provided for @pptxSaved.
  ///
  /// In en, this message translates to:
  /// **'PPTX saved. The live slide stays the same.'**
  String get pptxSaved;

  /// No description provided for @pptxOutside.
  ///
  /// In en, this message translates to:
  /// **'Part of this object is outside the slide.'**
  String get pptxOutside;

  /// No description provided for @pptxLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading slide objects…'**
  String get pptxLoading;

  /// No description provided for @pptxImport.
  ///
  /// In en, this message translates to:
  /// **'Import PowerPoint'**
  String get pptxImport;

  /// No description provided for @pptxChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking fonts…'**
  String get pptxChecking;

  /// No description provided for @pptxDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading {family}…'**
  String pptxDownloading(String family);

  /// No description provided for @pptxRendering.
  ///
  /// In en, this message translates to:
  /// **'Preparing slides'**
  String get pptxRendering;

  /// No description provided for @pptxRendered.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total} slides ready'**
  String pptxRendered(int done, int total);

  /// No description provided for @pptxSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving presentation…'**
  String get pptxSaving;

  /// No description provided for @planImportedPdf.
  ///
  /// In en, this message translates to:
  /// **'{file} · {count} slides from PDF'**
  String planImportedPdf(int count, String file);

  /// No description provided for @planImportedPowerPoint.
  ///
  /// In en, this message translates to:
  /// **'{file} · {count} slides from PowerPoint'**
  String planImportedPowerPoint(int count, String file);

  /// No description provided for @planImportedRenderer.
  ///
  /// In en, this message translates to:
  /// **'{file} · {count} slides rendered by myPresenter. Compare with the original or use a PDF to preserve the layout.'**
  String planImportedRenderer(int count, String file);

  /// No description provided for @planImportFont.
  ///
  /// In en, this message translates to:
  /// **'Missing font {font}. Slides {slides} can look different.'**
  String planImportFont(String font, String slides);

  /// No description provided for @planImportEmbedded.
  ///
  /// In en, this message translates to:
  /// **'Fonts from the file, used in myPresenter only: {fonts}'**
  String planImportEmbedded(String fonts);

  /// No description provided for @planImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Presentation import failed. {why}'**
  String planImportFailed(String why);

  /// No description provided for @planFindDeckFont.
  ///
  /// In en, this message translates to:
  /// **'Missing font {font}. Slides {slides} can look different.'**
  String planFindDeckFont(String font, String slides);

  /// No description provided for @planFindMayDiffer.
  ///
  /// In en, this message translates to:
  /// **'myPresenter rendered “{file}”. Check the slides against the original.'**
  String planFindMayDiffer(String file);

  /// No description provided for @setGeneral.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get setGeneral;

  /// No description provided for @setAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get setAppearance;

  /// No description provided for @setOperatorOnly.
  ///
  /// In en, this message translates to:
  /// **'These settings affect the operator window only. System accessibility settings stay in effect.'**
  String get setOperatorOnly;

  /// No description provided for @setText.
  ///
  /// In en, this message translates to:
  /// **'Minimum text size'**
  String get setText;

  /// No description provided for @setSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get setSystem;

  /// No description provided for @setContrast.
  ///
  /// In en, this message translates to:
  /// **'Increase contrast'**
  String get setContrast;

  /// No description provided for @setMotion.
  ///
  /// In en, this message translates to:
  /// **'Reduce motion'**
  String get setMotion;

  /// No description provided for @setReset.
  ///
  /// In en, this message translates to:
  /// **'Restore defaults'**
  String get setReset;

  /// No description provided for @setShortcuts.
  ///
  /// In en, this message translates to:
  /// **'Shortcuts'**
  String get setShortcuts;

  /// No description provided for @setShortcutTitle.
  ///
  /// In en, this message translates to:
  /// **'Keyboard shortcuts'**
  String get setShortcutTitle;

  /// No description provided for @setModeToggle.
  ///
  /// In en, this message translates to:
  /// **'Switch between Live and Edit'**
  String get setModeToggle;

  /// No description provided for @setModeHint.
  ///
  /// In en, this message translates to:
  /// **'When you switch, you keep your draft. The screens stay the same.'**
  String get setModeHint;

  /// No description provided for @setModeTab.
  ///
  /// In en, this message translates to:
  /// **'Use Ctrl+Tab to switch between Live and Edit'**
  String get setModeTab;

  /// No description provided for @setGuideKeys.
  ///
  /// In en, this message translates to:
  /// **'All shortcuts in Help'**
  String get setGuideKeys;

  /// No description provided for @setOutputKeys.
  ///
  /// In en, this message translates to:
  /// **'Keys that clear live output'**
  String get setOutputKeys;

  /// No description provided for @setStartup.
  ///
  /// In en, this message translates to:
  /// **'Open myPresenter at sign-in'**
  String get setStartup;

  /// No description provided for @setStartupError.
  ///
  /// In en, this message translates to:
  /// **'The sign-in setting did not change. Check Login Items.'**
  String get setStartupError;

  /// No description provided for @setStartupApprove.
  ///
  /// In en, this message translates to:
  /// **'Allow myPresenter in Login Items.'**
  String get setStartupApprove;

  /// No description provided for @setCheckedAt.
  ///
  /// In en, this message translates to:
  /// **'Last check · {time}'**
  String setCheckedAt(String time);

  /// No description provided for @setAutoUpdate.
  ///
  /// In en, this message translates to:
  /// **'myPresenter downloads updates in the background. You choose when to restart.'**
  String get setAutoUpdate;

  /// No description provided for @setUpdateChannel.
  ///
  /// In en, this message translates to:
  /// **'Update channel'**
  String get setUpdateChannel;

  /// No description provided for @setInstalledChannel.
  ///
  /// In en, this message translates to:
  /// **'As installed'**
  String get setInstalledChannel;

  /// No description provided for @setBetaHint.
  ///
  /// In en, this message translates to:
  /// **'Beta versions are for tests. Use Stable for services.'**
  String get setBetaHint;

  /// No description provided for @setVersionInfo.
  ///
  /// In en, this message translates to:
  /// **'Update settings'**
  String get setVersionInfo;

  /// No description provided for @setStable.
  ///
  /// In en, this message translates to:
  /// **'Stable'**
  String get setStable;

  /// No description provided for @setOutputs.
  ///
  /// In en, this message translates to:
  /// **'Outputs'**
  String get setOutputs;

  /// No description provided for @setRemote.
  ///
  /// In en, this message translates to:
  /// **'Remote control'**
  String get setRemote;

  /// No description provided for @setBackups.
  ///
  /// In en, this message translates to:
  /// **'Backups'**
  String get setBackups;

  /// No description provided for @setAutoLooks.
  ///
  /// In en, this message translates to:
  /// **'Automatic presets'**
  String get setAutoLooks;

  /// No description provided for @setHelp.
  ///
  /// In en, this message translates to:
  /// **'Help'**
  String get setHelp;

  /// No description provided for @setUpdates.
  ///
  /// In en, this message translates to:
  /// **'Updates'**
  String get setUpdates;

  /// No description provided for @setLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading settings…'**
  String get setLoading;

  /// No description provided for @posterTransition.
  ///
  /// In en, this message translates to:
  /// **'Poster transition'**
  String get posterTransition;

  /// No description provided for @posterCut.
  ///
  /// In en, this message translates to:
  /// **'Cut'**
  String get posterCut;

  /// No description provided for @posterFade.
  ///
  /// In en, this message translates to:
  /// **'Dissolve · 0.3 s'**
  String get posterFade;

  /// No description provided for @driveImport.
  ///
  /// In en, this message translates to:
  /// **'Import from Google Drive'**
  String get driveImport;

  /// No description provided for @driveMedia.
  ///
  /// In en, this message translates to:
  /// **'Use a public link to a PNG, JPG, WebP or MP4 file. Allow downloads.'**
  String get driveMedia;

  /// No description provided for @driveImage.
  ///
  /// In en, this message translates to:
  /// **'Use a public link to a PNG, JPG or WebP image. Allow downloads.'**
  String get driveImage;

  /// No description provided for @driveVideo.
  ///
  /// In en, this message translates to:
  /// **'Use a public link to an MP4 video. Allow downloads.'**
  String get driveVideo;

  /// No description provided for @driveImageLimit.
  ///
  /// In en, this message translates to:
  /// **'Choose a PNG, JPG or WebP image up to 24 MB.'**
  String get driveImageLimit;

  /// No description provided for @driveVideoLimit.
  ///
  /// In en, this message translates to:
  /// **'Choose an MP4 video up to 512 MB.'**
  String get driveVideoLimit;

  /// No description provided for @driveMediaLimit.
  ///
  /// In en, this message translates to:
  /// **'Choose a PNG, JPG or WebP image up to 24 MB or an MP4 video up to 512 MB.'**
  String get driveMediaLimit;

  /// No description provided for @driveMediaBackground.
  ///
  /// In en, this message translates to:
  /// **'You can find the file in the library when the import finishes.'**
  String get driveMediaBackground;

  /// No description provided for @mediaChangeLink.
  ///
  /// In en, this message translates to:
  /// **'Change link'**
  String get mediaChangeLink;

  /// No description provided for @mediaFormat.
  ///
  /// In en, this message translates to:
  /// **'Import as'**
  String get mediaFormat;

  /// No description provided for @mediaPageCount.
  ///
  /// In en, this message translates to:
  /// **'Page {page} of {count}'**
  String mediaPageCount(int page, int count);

  /// No description provided for @mediaDuration.
  ///
  /// In en, this message translates to:
  /// **'{seconds} s'**
  String mediaDuration(String seconds);

  /// No description provided for @mediaImportPoster.
  ///
  /// In en, this message translates to:
  /// **'Import poster'**
  String get mediaImportPoster;

  /// No description provided for @mediaImportVideo.
  ///
  /// In en, this message translates to:
  /// **'Import video'**
  String get mediaImportVideo;

  /// No description provided for @mediaCanvaHelp.
  ///
  /// In en, this message translates to:
  /// **'In Canva, open Share and copy the public view link.'**
  String get mediaCanvaHelp;

  /// No description provided for @mediaShelfEmpty.
  ///
  /// In en, this message translates to:
  /// **'No posters or videos yet'**
  String get mediaShelfEmpty;

  /// No description provided for @canvaMedia.
  ///
  /// In en, this message translates to:
  /// **'Media from Canva'**
  String get canvaMedia;

  /// No description provided for @canvaPagesCheck.
  ///
  /// In en, this message translates to:
  /// **'Check pages'**
  String get canvaPagesCheck;

  /// No description provided for @canvaMediaSetup.
  ///
  /// In en, this message translates to:
  /// **'Ask your administrator to enable Canva media on the myPlan server.'**
  String get canvaMediaSetup;

  /// No description provided for @canvaPoster.
  ///
  /// In en, this message translates to:
  /// **'Poster'**
  String get canvaPoster;

  /// No description provided for @canvaVideo.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get canvaVideo;

  /// No description provided for @canvaAudioTrack.
  ///
  /// In en, this message translates to:
  /// **'Audio track'**
  String get canvaAudioTrack;

  /// No description provided for @canvaSilent.
  ///
  /// In en, this message translates to:
  /// **'No audio track'**
  String get canvaSilent;

  /// No description provided for @canvaNoClip.
  ///
  /// In en, this message translates to:
  /// **'No verified motion. Choose another page or import an MP4.'**
  String get canvaNoClip;

  /// No description provided for @canvaFinalImage.
  ///
  /// In en, this message translates to:
  /// **'JPG · Still image'**
  String get canvaFinalImage;

  /// No description provided for @canvaEarlier.
  ///
  /// In en, this message translates to:
  /// **'Previous page'**
  String get canvaEarlier;

  /// No description provided for @canvaLater.
  ///
  /// In en, this message translates to:
  /// **'Next page'**
  String get canvaLater;

  /// No description provided for @canvaMediaFailure.
  ///
  /// In en, this message translates to:
  /// **'Could not prepare this page. Check the link or import a JPG or MP4 file.'**
  String get canvaMediaFailure;

  /// No description provided for @driveLink.
  ///
  /// In en, this message translates to:
  /// **'Google Drive file link'**
  String get driveLink;

  /// No description provided for @driveHint.
  ///
  /// In en, this message translates to:
  /// **'Use a publicly downloadable PDF or PPTX. Google Slides imports as a PDF.'**
  String get driveHint;

  /// No description provided for @driveCheck.
  ///
  /// In en, this message translates to:
  /// **'Checking access and preparing the file…'**
  String get driveCheck;

  /// No description provided for @driveReceive.
  ///
  /// In en, this message translates to:
  /// **'Receiving file at the booth'**
  String get driveReceive;

  /// No description provided for @driveLinkError.
  ///
  /// In en, this message translates to:
  /// **'Paste the link to one Google Drive file.'**
  String get driveLinkError;

  /// No description provided for @driveAccess.
  ///
  /// In en, this message translates to:
  /// **'In Google Drive, select Share. Set access to Anyone with the link and Viewer. Allow downloads.'**
  String get driveAccess;

  /// No description provided for @driveFileError.
  ///
  /// In en, this message translates to:
  /// **'Choose a readable PDF or PPTX up to 64 MB. If Google Slides cannot export the file, share a PDF or PPTX instead.'**
  String get driveFileError;

  /// No description provided for @driveBusy.
  ///
  /// In en, this message translates to:
  /// **'The server is busy. Try again later.'**
  String get driveBusy;

  /// No description provided for @driveChanged.
  ///
  /// In en, this message translates to:
  /// **'The file changed during import. Check the link and try again.'**
  String get driveChanged;

  /// No description provided for @driveUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Cannot reach Google Drive. Check the booth connection to myPlan.'**
  String get driveUnavailable;

  /// No description provided for @driveSetup.
  ///
  /// In en, this message translates to:
  /// **'Ask the administrator to enable Google Drive on the myPlan server.'**
  String get driveSetup;

  /// No description provided for @studioStreaming.
  ///
  /// In en, this message translates to:
  /// **'Streaming'**
  String get studioStreaming;

  /// No description provided for @studioStreamOff.
  ///
  /// In en, this message translates to:
  /// **'Stream off'**
  String get studioStreamOff;

  /// No description provided for @studioRecording.
  ///
  /// In en, this message translates to:
  /// **'Recording'**
  String get studioRecording;

  /// No description provided for @studioRecordOff.
  ///
  /// In en, this message translates to:
  /// **'Recording off'**
  String get studioRecordOff;

  /// No description provided for @studioRecordPaused.
  ///
  /// In en, this message translates to:
  /// **'Recording paused'**
  String get studioRecordPaused;

  /// No description provided for @studioReconnecting.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting…'**
  String get studioReconnecting;

  /// No description provided for @studioNdiActive.
  ///
  /// In en, this message translates to:
  /// **'myPresenter NDI active'**
  String get studioNdiActive;

  /// No description provided for @studioNdiIdle.
  ///
  /// In en, this message translates to:
  /// **'myPresenter NDI idle'**
  String get studioNdiIdle;

  /// No description provided for @studioSkipped.
  ///
  /// In en, this message translates to:
  /// **'Skipped frames'**
  String get studioSkipped;

  /// No description provided for @studioCongestion.
  ///
  /// In en, this message translates to:
  /// **'Congestion'**
  String get studioCongestion;

  /// No description provided for @setStudioLead.
  ///
  /// In en, this message translates to:
  /// **'Readiness checks these connections. Leave an address blank to skip that check.'**
  String get setStudioLead;

  /// No description provided for @setStudioVmix.
  ///
  /// In en, this message translates to:
  /// **'vMix API address'**
  String get setStudioVmix;

  /// No description provided for @setStudioVmixError.
  ///
  /// In en, this message translates to:
  /// **'Use an HTTP address such as http://127.0.0.1:8088/api. Omit passwords and query parameters.'**
  String get setStudioVmixError;

  /// No description provided for @setStudioObs.
  ///
  /// In en, this message translates to:
  /// **'OBS computer'**
  String get setStudioObs;

  /// No description provided for @setStudioObsError.
  ///
  /// In en, this message translates to:
  /// **'Enter a computer name or IPv4 address. Enter the port separately.'**
  String get setStudioObsError;

  /// No description provided for @setStudioPort.
  ///
  /// In en, this message translates to:
  /// **'WebSocket port'**
  String get setStudioPort;

  /// No description provided for @setStudioPasswordMac.
  ///
  /// In en, this message translates to:
  /// **'If OBS needs a password, save it in Keychain Access with the name myPresenter and the account obs.'**
  String get setStudioPasswordMac;

  /// No description provided for @setStudioPassword.
  ///
  /// In en, this message translates to:
  /// **'If OBS requires a password, store it as myPresenter/obs in Windows Credential Manager on this computer'**
  String get setStudioPassword;

  /// No description provided for @setAfterLive.
  ///
  /// In en, this message translates to:
  /// **'Available after the Live session ends.'**
  String get setAfterLive;

  /// No description provided for @setDiscardTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard pending settings?'**
  String get setDiscardTitle;

  /// No description provided for @setDiscardHint.
  ///
  /// In en, this message translates to:
  /// **'The booth will keep its current settings'**
  String get setDiscardHint;

  /// No description provided for @setPending.
  ///
  /// In en, this message translates to:
  /// **'Pending changes'**
  String get setPending;

  /// No description provided for @setEditing.
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get setEditing;

  /// No description provided for @frCheckSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving settings…'**
  String get frCheckSaving;

  /// No description provided for @frKeepLibrary.
  ///
  /// In en, this message translates to:
  /// **'Keep this library'**
  String get frKeepLibrary;

  /// No description provided for @frKeepLibraryHint.
  ///
  /// In en, this message translates to:
  /// **'To replace the library, open Settings > Import and backups'**
  String get frKeepLibraryHint;

  /// No description provided for @frKeepOutputs.
  ///
  /// In en, this message translates to:
  /// **'Keep current outputs'**
  String get frKeepOutputs;

  /// No description provided for @frOutputsReplace.
  ///
  /// In en, this message translates to:
  /// **'Use the display assignments from this setup. This replaces the current outputs and can affect display presets.'**
  String get frOutputsReplace;

  /// No description provided for @frCheckKept.
  ///
  /// In en, this message translates to:
  /// **'Library unchanged'**
  String get frCheckKept;

  /// No description provided for @frRoleChange.
  ///
  /// In en, this message translates to:
  /// **'Change outputs'**
  String get frRoleChange;

  /// No description provided for @frCheckPending.
  ///
  /// In en, this message translates to:
  /// **'Wait for the import to finish before you change the setup'**
  String get frCheckPending;

  /// No description provided for @healthLocalOnly.
  ///
  /// In en, this message translates to:
  /// **'Use Readiness on the booth computer to apply or undo fixes'**
  String get healthLocalOnly;

  /// No description provided for @healthOffline.
  ///
  /// In en, this message translates to:
  /// **'System check unavailable. Reconnect to the booth.'**
  String get healthOffline;

  /// No description provided for @frRemoveOutput.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}'**
  String frRemoveOutput(String name);

  /// No description provided for @frSaveImport.
  ///
  /// In en, this message translates to:
  /// **'Save and import'**
  String get frSaveImport;

  /// No description provided for @frSave.
  ///
  /// In en, this message translates to:
  /// **'Save settings'**
  String get frSave;

  /// No description provided for @frRetrySave.
  ///
  /// In en, this message translates to:
  /// **'Retry save'**
  String get frRetrySave;

  /// No description provided for @setLibrary.
  ///
  /// In en, this message translates to:
  /// **'Import and backups'**
  String get setLibrary;

  /// No description provided for @setRestoring.
  ///
  /// In en, this message translates to:
  /// **'Restoring library…'**
  String get setRestoring;

  /// No description provided for @setBackupSettings.
  ///
  /// In en, this message translates to:
  /// **'Backup settings'**
  String get setBackupSettings;

  /// No description provided for @setAllBackups.
  ///
  /// In en, this message translates to:
  /// **'Show all backups'**
  String get setAllBackups;

  /// No description provided for @setFewerBackups.
  ///
  /// In en, this message translates to:
  /// **'Show latest four'**
  String get setFewerBackups;

  /// No description provided for @setDetails.
  ///
  /// In en, this message translates to:
  /// **'Assistant key and settings file location'**
  String get setDetails;

  /// No description provided for @setTokenTitle.
  ///
  /// In en, this message translates to:
  /// **'Replace the API token?'**
  String get setTokenTitle;

  /// No description provided for @healthHideSteps.
  ///
  /// In en, this message translates to:
  /// **'Hide steps'**
  String get healthHideSteps;

  /// No description provided for @boothEnable.
  ///
  /// In en, this message translates to:
  /// **'Allow remote access'**
  String get boothEnable;

  /// No description provided for @setStudio.
  ///
  /// In en, this message translates to:
  /// **'Studio connections'**
  String get setStudio;

  /// No description provided for @setGroupComputer.
  ///
  /// In en, this message translates to:
  /// **'This computer'**
  String get setGroupComputer;

  /// No description provided for @setGroupOperator.
  ///
  /// In en, this message translates to:
  /// **'Operator'**
  String get setGroupOperator;

  /// No description provided for @setWhereMac.
  ///
  /// In en, this message translates to:
  /// **'Settings are in ~/Library/Application Support/myPresenter/settings.json'**
  String get setWhereMac;

  /// No description provided for @setWhere.
  ///
  /// In en, this message translates to:
  /// **'Saved on this computer in %LOCALAPPDATA%\\myPresenter\\settings.json'**
  String get setWhere;

  /// No description provided for @setLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get setLanguage;

  /// No description provided for @setTextSizeMac.
  ///
  /// In en, this message translates to:
  /// **'To change text size, open System Settings > Accessibility > Display > Text size'**
  String get setTextSizeMac;

  /// No description provided for @setTextSize.
  ///
  /// In en, this message translates to:
  /// **'To change text size, open Windows Settings > Accessibility > Text size'**
  String get setTextSize;

  /// No description provided for @setClick.
  ///
  /// In en, this message translates to:
  /// **'Slide click in Live'**
  String get setClick;

  /// No description provided for @setClickLive.
  ///
  /// In en, this message translates to:
  /// **'Goes live immediately'**
  String get setClickLive;

  /// No description provided for @setClickCue.
  ///
  /// In en, this message translates to:
  /// **'Cue, then Space'**
  String get setClickCue;

  /// No description provided for @setJumpLetters.
  ///
  /// In en, this message translates to:
  /// **'Show song sections with letter keys'**
  String get setJumpLetters;

  /// No description provided for @setJumpHint.
  ///
  /// In en, this message translates to:
  /// **'In Live, C shows the next chorus and V shows the next verse immediately'**
  String get setJumpHint;

  /// No description provided for @setAgain.
  ///
  /// In en, this message translates to:
  /// **'Repeat setup'**
  String get setAgain;

  /// No description provided for @setAgainHint.
  ///
  /// In en, this message translates to:
  /// **'Review the setup. You keep your library and can keep your outputs.'**
  String get setAgainHint;

  /// No description provided for @setLocked.
  ///
  /// In en, this message translates to:
  /// **'Service in progress. Unlock to edit, then select Apply to change live settings.'**
  String get setLocked;

  /// No description provided for @setUnlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get setUnlock;

  /// No description provided for @setApply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get setApply;

  /// No description provided for @setDiscard.
  ///
  /// In en, this message translates to:
  /// **'Discard changes'**
  String get setDiscard;

  /// No description provided for @setDevice.
  ///
  /// In en, this message translates to:
  /// **'Output device'**
  String get setDevice;

  /// No description provided for @setDeviceDefault.
  ///
  /// In en, this message translates to:
  /// **'Default audio output'**
  String get setDeviceDefault;

  /// No description provided for @setDeviceNone.
  ///
  /// In en, this message translates to:
  /// **'No local audio'**
  String get setDeviceNone;

  /// No description provided for @setDeviceGone.
  ///
  /// In en, this message translates to:
  /// **'{name} (not connected)'**
  String setDeviceGone(String name);

  /// No description provided for @setChannels.
  ///
  /// In en, this message translates to:
  /// **'Channels'**
  String get setChannels;

  /// No description provided for @setGain.
  ///
  /// In en, this message translates to:
  /// **'Gain (dB)'**
  String get setGain;

  /// No description provided for @setDelay.
  ///
  /// In en, this message translates to:
  /// **'Delay (ms)'**
  String get setDelay;

  /// No description provided for @setRange.
  ///
  /// In en, this message translates to:
  /// **'Type a number from {min} to {max}'**
  String setRange(String min, String max);

  /// No description provided for @setNdiAudio.
  ///
  /// In en, this message translates to:
  /// **'Send audio over NDI'**
  String get setNdiAudio;

  /// No description provided for @ndiTrademark.
  ///
  /// In en, this message translates to:
  /// **'NDI® is a registered trademark of Vizrt NDI AB.'**
  String get ndiTrademark;

  /// No description provided for @ndiWebsite.
  ///
  /// In en, this message translates to:
  /// **'Open ndi.video in the browser'**
  String get ndiWebsite;

  /// No description provided for @setNdiAudioHint.
  ///
  /// In en, this message translates to:
  /// **'Turn this off if vMix gets audio from the mixer. This prevents duplicate audio.'**
  String get setNdiAudioHint;

  /// No description provided for @setTestTone.
  ///
  /// In en, this message translates to:
  /// **'Play test sound'**
  String get setTestTone;

  /// No description provided for @setTestToneHint.
  ///
  /// In en, this message translates to:
  /// **'1 kHz at -18 dBFS for 2 seconds, through the chosen device only. Check the mixer first.'**
  String get setTestToneHint;

  /// No description provided for @setTonePlayed.
  ///
  /// In en, this message translates to:
  /// **'Test sound played'**
  String get setTonePlayed;

  /// No description provided for @setToneNoDevice.
  ///
  /// In en, this message translates to:
  /// **'No audio device available. Select a connected device and try again.'**
  String get setToneNoDevice;

  /// No description provided for @setOutputsBody.
  ///
  /// In en, this message translates to:
  /// **'Configure outputs, display presets and Stage layouts in Screens'**
  String get setOutputsBody;

  /// No description provided for @setOpenScreens.
  ///
  /// In en, this message translates to:
  /// **'Open Screens'**
  String get setOpenScreens;

  /// No description provided for @setRemoteBody.
  ///
  /// In en, this message translates to:
  /// **'Other apps can control myPresenter through the API. Only apps on other computers need a token.'**
  String get setRemoteBody;

  /// No description provided for @setWho.
  ///
  /// In en, this message translates to:
  /// **'Who can connect'**
  String get setWho;

  /// No description provided for @setThisComputer.
  ///
  /// In en, this message translates to:
  /// **'This computer only'**
  String get setThisComputer;

  /// No description provided for @setNetwork.
  ///
  /// In en, this message translates to:
  /// **'Allow local network'**
  String get setNetwork;

  /// No description provided for @setAddress.
  ///
  /// In en, this message translates to:
  /// **'API address'**
  String get setAddress;

  /// No description provided for @setToken.
  ///
  /// In en, this message translates to:
  /// **'Token'**
  String get setToken;

  /// No description provided for @setShowToken.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get setShowToken;

  /// No description provided for @setHideToken.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get setHideToken;

  /// No description provided for @setCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get setCopy;

  /// No description provided for @setNewToken.
  ///
  /// In en, this message translates to:
  /// **'Replace token'**
  String get setNewToken;

  /// No description provided for @setNewTokenHint.
  ///
  /// In en, this message translates to:
  /// **'Apps that use the old token will disconnect. Give them the new token to reconnect.'**
  String get setNewTokenHint;

  /// No description provided for @setTokenMade.
  ///
  /// In en, this message translates to:
  /// **'Token replaced. Update the token in each connected app.'**
  String get setTokenMade;

  /// No description provided for @setCopied.
  ///
  /// In en, this message translates to:
  /// **'Token copied'**
  String get setCopied;

  /// No description provided for @setBackupFolder.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get setBackupFolder;

  /// No description provided for @setBackupDefault.
  ///
  /// In en, this message translates to:
  /// **'Leave the folder blank to use D:\\mypresenter\\backups. If this computer has no D: drive, backups go next to the library.'**
  String get setBackupDefault;

  /// No description provided for @setBackupKeep.
  ///
  /// In en, this message translates to:
  /// **'Backups kept'**
  String get setBackupKeep;

  /// No description provided for @setBackupWhen.
  ///
  /// In en, this message translates to:
  /// **'myPresenter creates a backup at startup and every night at 00:00'**
  String get setBackupWhen;

  /// No description provided for @setAutoOn.
  ///
  /// In en, this message translates to:
  /// **'Match the preset and Stage layout to the slide'**
  String get setAutoOn;

  /// No description provided for @setAutoBody.
  ///
  /// In en, this message translates to:
  /// **'A slide preset takes priority over the preset in Live. The content default applies when neither is set.'**
  String get setAutoBody;

  /// No description provided for @setAutoFromLibrary.
  ///
  /// In en, this message translates to:
  /// **'{name} (from the library)'**
  String setAutoFromLibrary(String name);

  /// No description provided for @setAutoNone.
  ///
  /// In en, this message translates to:
  /// **'No change'**
  String get setAutoNone;

  /// No description provided for @setAutoPictures.
  ///
  /// In en, this message translates to:
  /// **'Pictures and videos on {screen}'**
  String setAutoPictures(String screen);

  /// No description provided for @setAutoPicturesHint.
  ///
  /// In en, this message translates to:
  /// **'Stage layout for {screen} when a slide contains only an image or video'**
  String setAutoPicturesHint(String screen);

  /// No description provided for @setHelpKey.
  ///
  /// In en, this message translates to:
  /// **'Assistant key installed'**
  String get setHelpKey;

  /// No description provided for @setHelpNoKey.
  ///
  /// In en, this message translates to:
  /// **'The assistant needs an Anthropic key.'**
  String get setHelpNoKey;

  /// No description provided for @setHelpWhereMac.
  ///
  /// In en, this message translates to:
  /// **'In Keychain Access, save the key with the name myPresenter and the account anthropic.'**
  String get setHelpWhereMac;

  /// No description provided for @setHelpWhere.
  ///
  /// In en, this message translates to:
  /// **'Store the key as myPresenter/anthropic in Windows Credential Manager'**
  String get setHelpWhere;

  /// No description provided for @setVersion.
  ///
  /// In en, this message translates to:
  /// **'Version {v}'**
  String setVersion(String v);

  /// No description provided for @setUpdateReady.
  ///
  /// In en, this message translates to:
  /// **'Version {v} is downloaded and ready to install'**
  String setUpdateReady(String v);

  /// No description provided for @setUpdateError.
  ///
  /// In en, this message translates to:
  /// **'The last check did not finish: {why}'**
  String setUpdateError(String why);

  /// No description provided for @setNotSaved.
  ///
  /// In en, this message translates to:
  /// **'Not saved: {why}'**
  String setNotSaved(String why);

  /// No description provided for @setCoreLost.
  ///
  /// In en, this message translates to:
  /// **'The core isn’t responding. Settings can’t load or save.'**
  String get setCoreLost;

  /// No description provided for @frTitle.
  ///
  /// In en, this message translates to:
  /// **'Set up this computer'**
  String get frTitle;

  /// No description provided for @frStepLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language and library'**
  String get frStepLanguage;

  /// No description provided for @frStepDisplays.
  ///
  /// In en, this message translates to:
  /// **'Displays'**
  String get frStepDisplays;

  /// No description provided for @frStepOutputs.
  ///
  /// In en, this message translates to:
  /// **'Outputs'**
  String get frStepOutputs;

  /// No description provided for @frStepAudio.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get frStepAudio;

  /// No description provided for @frStepLibrary.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get frStepLibrary;

  /// No description provided for @frStepCheck.
  ///
  /// In en, this message translates to:
  /// **'Summary'**
  String get frStepCheck;

  /// No description provided for @frTryTip.
  ///
  /// In en, this message translates to:
  /// **'Practice with sample slides. Nothing goes to the room or the stream.'**
  String get frTryTip;

  /// No description provided for @frChooseStart.
  ///
  /// In en, this message translates to:
  /// **'Choose a library'**
  String get frChooseStart;

  /// No description provided for @frRoom.
  ///
  /// In en, this message translates to:
  /// **'Display setup'**
  String get frRoom;

  /// No description provided for @frLocal.
  ///
  /// In en, this message translates to:
  /// **'Operator only'**
  String get frLocal;

  /// No description provided for @frProjector.
  ///
  /// In en, this message translates to:
  /// **'Operator and Audience'**
  String get frProjector;

  /// No description provided for @frTwoScreens.
  ///
  /// In en, this message translates to:
  /// **'Operator, Audience and Stage'**
  String get frTwoScreens;

  /// No description provided for @frLaptop.
  ///
  /// In en, this message translates to:
  /// **'One display detected. Extend the desktop to use a projector.'**
  String get frLaptop;

  /// No description provided for @frReserve.
  ///
  /// In en, this message translates to:
  /// **'Keep a display free for the operator'**
  String get frReserve;

  /// No description provided for @frOperatorHere.
  ///
  /// In en, this message translates to:
  /// **'Use display {n} for the operator'**
  String frOperatorHere(int n);

  /// No description provided for @frDisplayTools.
  ///
  /// In en, this message translates to:
  /// **'NDI and frame rate'**
  String get frDisplayTools;

  /// No description provided for @frDisplayRate.
  ///
  /// In en, this message translates to:
  /// **'Frame rate'**
  String get frDisplayRate;

  /// No description provided for @frLocalSummary.
  ///
  /// In en, this message translates to:
  /// **'Ready for practice. Audience, Stage and NDI outputs are off.'**
  String get frLocalSummary;

  /// No description provided for @frFirstService.
  ///
  /// In en, this message translates to:
  /// **'In Live, select Add rundown. Use an outline or add your own segments.'**
  String get frFirstService;

  /// No description provided for @frReturnSetup.
  ///
  /// In en, this message translates to:
  /// **'Back to setup'**
  String get frReturnSetup;

  /// No description provided for @frNdiNameError.
  ///
  /// In en, this message translates to:
  /// **'Give each NDI output a different name'**
  String get frNdiNameError;

  /// No description provided for @frWelcome.
  ///
  /// In en, this message translates to:
  /// **'Welcome to myPresenter'**
  String get frWelcome;

  /// No description provided for @frWelcomeBody.
  ///
  /// In en, this message translates to:
  /// **'Select a library. Imports include output settings you can change in Edit.'**
  String get frWelcomeBody;

  /// No description provided for @frStepOf.
  ///
  /// In en, this message translates to:
  /// **'Step {n} of {total}'**
  String frStepOf(int n, int total);

  /// No description provided for @frBack.
  ///
  /// In en, this message translates to:
  /// **'Back: {step}'**
  String frBack(String step);

  /// No description provided for @frNext.
  ///
  /// In en, this message translates to:
  /// **'Next: {step}'**
  String frNext(String step);

  /// No description provided for @frStart.
  ///
  /// In en, this message translates to:
  /// **'Start myPresenter'**
  String get frStart;

  /// No description provided for @frDisplaysBody.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{myPresenter found 1 display.} other{myPresenter found {n} displays.}} Choose what each one is for.'**
  String frDisplaysBody(int n);

  /// No description provided for @frNoDisplays.
  ///
  /// In en, this message translates to:
  /// **'No displays detected. You can still send outputs over NDI.'**
  String get frNoDisplays;

  /// No description provided for @frDisplayN.
  ///
  /// In en, this message translates to:
  /// **'Display {n}'**
  String frDisplayN(int n);

  /// No description provided for @frMain.
  ///
  /// In en, this message translates to:
  /// **'Primary display'**
  String get frMain;

  /// No description provided for @frRoleOperator.
  ///
  /// In en, this message translates to:
  /// **'Operator'**
  String get frRoleOperator;

  /// No description provided for @frRoleAudience.
  ///
  /// In en, this message translates to:
  /// **'Audience'**
  String get frRoleAudience;

  /// No description provided for @frRoleStage.
  ///
  /// In en, this message translates to:
  /// **'Stage'**
  String get frRoleStage;

  /// No description provided for @frRoleUnused.
  ///
  /// In en, this message translates to:
  /// **'Not used'**
  String get frRoleUnused;

  /// No description provided for @frIdentify.
  ///
  /// In en, this message translates to:
  /// **'Identify displays'**
  String get frIdentify;

  /// No description provided for @frIdentifyHint.
  ///
  /// In en, this message translates to:
  /// **'Show display numbers for 3 seconds'**
  String get frIdentifyHint;

  /// No description provided for @frIdentifyLive.
  ///
  /// In en, this message translates to:
  /// **'Content is live. Clear the outputs before showing display numbers.'**
  String get frIdentifyLive;

  /// No description provided for @frNdiYes.
  ///
  /// In en, this message translates to:
  /// **'The NDI runtime is installed, so outputs can also go to vMix, OBS or other programs over the network'**
  String get frNdiYes;

  /// No description provided for @frNdiNo.
  ///
  /// In en, this message translates to:
  /// **'NDI is unavailable on this computer. Check the NDI runtime before you connect the mixer.'**
  String get frNdiNo;

  /// No description provided for @frAddNdi.
  ///
  /// In en, this message translates to:
  /// **'Add NDI output'**
  String get frAddNdi;

  /// No description provided for @frMixerRate.
  ///
  /// In en, this message translates to:
  /// **'Mixer frame rate'**
  String get frMixerRate;

  /// No description provided for @frNoOutputs.
  ///
  /// In en, this message translates to:
  /// **'No outputs yet. Assign a display to Audience or Stage, or add an NDI output.'**
  String get frNoOutputs;

  /// No description provided for @frImportNote.
  ///
  /// In en, this message translates to:
  /// **'An import replaces the output settings'**
  String get frImportNote;

  /// No description provided for @frAudioBody.
  ///
  /// In en, this message translates to:
  /// **'Choose where to play music and video sound'**
  String get frAudioBody;

  /// No description provided for @frToneHint.
  ///
  /// In en, this message translates to:
  /// **'Check the mixer first. The 1 kHz tone lasts 2 seconds.'**
  String get frToneHint;

  /// No description provided for @frNdiActive.
  ///
  /// In en, this message translates to:
  /// **'Audio over NDI is on'**
  String get frNdiActive;

  /// No description provided for @frAudioControls.
  ///
  /// In en, this message translates to:
  /// **'Channels, gain and delay'**
  String get frAudioControls;

  /// No description provided for @frLibImport.
  ///
  /// In en, this message translates to:
  /// **'Import from ProPresenter'**
  String get frLibImport;

  /// No description provided for @frLibFound.
  ///
  /// In en, this message translates to:
  /// **'Found in {path}: {n, plural, =1{1 presentation} other{{n} presentations}}. Media stays where it is.'**
  String frLibFound(String path, int n);

  /// No description provided for @frLibChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose the ProPresenter folder that contains Libraries. Keep the media in place.'**
  String get frLibChoose;

  /// No description provided for @setImportFolder.
  ///
  /// In en, this message translates to:
  /// **'Replace the library with presentations from {folder}?'**
  String setImportFolder(String folder);

  /// No description provided for @setBackupBeside.
  ///
  /// In en, this message translates to:
  /// **'Leave the folder blank to save backups next to the library.'**
  String get setBackupBeside;

  /// No description provided for @frLibNotFound.
  ///
  /// In en, this message translates to:
  /// **'No ProPresenter folder on this computer (Documents\\ProPresenter).'**
  String get frLibNotFound;

  /// No description provided for @frLibTest.
  ///
  /// In en, this message translates to:
  /// **'Use test library'**
  String get frLibTest;

  /// No description provided for @frLibTestBody.
  ///
  /// In en, this message translates to:
  /// **'Download a copy of the church library. Your changes stay on this computer.'**
  String get frLibTestBody;

  /// No description provided for @frCheckTestLoading.
  ///
  /// In en, this message translates to:
  /// **'Library download in progress. It continues after startup.'**
  String get frCheckTestLoading;

  /// No description provided for @frCheckOutputsTest.
  ///
  /// In en, this message translates to:
  /// **'Outputs from the church library. Change them in Edit > Outputs.'**
  String get frCheckOutputsTest;

  /// No description provided for @frLibEmpty.
  ///
  /// In en, this message translates to:
  /// **'Start empty'**
  String get frLibEmpty;

  /// No description provided for @frLibEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Assign displays, then start with a service outline or build your own in Edit'**
  String get frLibEmptyBody;

  /// No description provided for @frCheckSaved.
  ///
  /// In en, this message translates to:
  /// **'Settings saved on this computer'**
  String get frCheckSaved;

  /// No description provided for @frCheckNotSaved.
  ///
  /// In en, this message translates to:
  /// **'Settings not saved: {why}'**
  String frCheckNotSaved(String why);

  /// No description provided for @frCheckOutputs.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 output} other{{n} outputs}}: {names}'**
  String frCheckOutputs(int n, String names);

  /// No description provided for @frCheckNoOutputs.
  ///
  /// In en, this message translates to:
  /// **'No outputs. Add one in Edit > Outputs.'**
  String get frCheckNoOutputs;

  /// No description provided for @frCheckOutputsPP.
  ///
  /// In en, this message translates to:
  /// **'Outputs from ProPresenter. Change them in Edit > Outputs.'**
  String get frCheckOutputsPP;

  /// No description provided for @frCheckTone.
  ///
  /// In en, this message translates to:
  /// **'Audio: {device}. Test sound played.'**
  String frCheckTone(String device);

  /// No description provided for @frCheckNoTone.
  ///
  /// In en, this message translates to:
  /// **'Audio: {device}. No test sound played yet.'**
  String frCheckNoTone(String device);

  /// No description provided for @frCheckImporting.
  ///
  /// In en, this message translates to:
  /// **'ProPresenter import in progress. It continues after startup.'**
  String get frCheckImporting;

  /// No description provided for @frCheckImported.
  ///
  /// In en, this message translates to:
  /// **'Library: {n, plural, =1{1 presentation imported} other{{n} presentations imported}}'**
  String frCheckImported(int n);

  /// No description provided for @frCheckImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Library: not imported. {why}'**
  String frCheckImportFailed(String why);

  /// No description provided for @frCheckEmpty.
  ///
  /// In en, this message translates to:
  /// **'Library: empty'**
  String get frCheckEmpty;

  /// No description provided for @frCheckLocal.
  ///
  /// In en, this message translates to:
  /// **'Only this computer can use the API'**
  String get frCheckLocal;

  /// No description provided for @frCheckNetwork.
  ///
  /// In en, this message translates to:
  /// **'Other computers can use the API with a token'**
  String get frCheckNetwork;

  /// No description provided for @frApiSettings.
  ///
  /// In en, this message translates to:
  /// **'Manage API access'**
  String get frApiSettings;

  /// No description provided for @frApiSettingsTip.
  ///
  /// In en, this message translates to:
  /// **'Manage API access. Closes setup and opens Local API in Settings. Access does not change.'**
  String get frApiSettingsTip;

  /// No description provided for @frFinishHint.
  ///
  /// In en, this message translates to:
  /// **'myPresenter backs up the library each night'**
  String get frFinishHint;

  /// No description provided for @scrDefaultsLive.
  ///
  /// In en, this message translates to:
  /// **'Service in progress. Changes save immediately.'**
  String get scrDefaultsLive;

  /// No description provided for @scrDefaultsUnlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock defaults'**
  String get scrDefaultsUnlock;

  /// No description provided for @scrDefaultsSave.
  ///
  /// In en, this message translates to:
  /// **'Changes save immediately'**
  String get scrDefaultsSave;

  /// No description provided for @scrStageSyncHint.
  ///
  /// In en, this message translates to:
  /// **'Choosing a preset also selects the matching Stage layout, if available'**
  String get scrStageSyncHint;

  /// No description provided for @scrPresetLive.
  ///
  /// In en, this message translates to:
  /// **'This preset is live. Saving updates the screens that use it immediately.'**
  String get scrPresetLive;

  /// No description provided for @scrPresetLater.
  ///
  /// In en, this message translates to:
  /// **'This preset is not live. Saved changes appear the next time you use it.'**
  String get scrPresetLater;

  /// No description provided for @scrPresetUnlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock preset'**
  String get scrPresetUnlock;

  /// No description provided for @scrEmpty.
  ///
  /// In en, this message translates to:
  /// **'Add an output to choose a destination'**
  String get scrEmpty;

  /// No description provided for @scrLayoutLive.
  ///
  /// In en, this message translates to:
  /// **'Apply saves all pending changes. Screens that use the changed settings update immediately.'**
  String get scrLayoutLive;

  /// No description provided for @scrLocked.
  ///
  /// In en, this message translates to:
  /// **'Service in progress. Apply updates the screens immediately.'**
  String get scrLocked;

  /// No description provided for @scrUnlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock outputs'**
  String get scrUnlock;

  /// No description provided for @scrPending.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 pending change} other{{n} pending changes}}'**
  String scrPending(int n);

  /// No description provided for @scrApplied.
  ///
  /// In en, this message translates to:
  /// **'Applied. The screens show the change now.'**
  String get scrApplied;

  /// No description provided for @scrOutputs.
  ///
  /// In en, this message translates to:
  /// **'Outputs'**
  String get scrOutputs;

  /// No description provided for @scrScreen.
  ///
  /// In en, this message translates to:
  /// **'Screen'**
  String get scrScreen;

  /// No description provided for @scrKind.
  ///
  /// In en, this message translates to:
  /// **'Kind'**
  String get scrKind;

  /// No description provided for @scrDestination.
  ///
  /// In en, this message translates to:
  /// **'Destination'**
  String get scrDestination;

  /// No description provided for @scrFormat.
  ///
  /// In en, this message translates to:
  /// **'Format'**
  String get scrFormat;

  /// No description provided for @scrAlpha.
  ///
  /// In en, this message translates to:
  /// **'Alpha'**
  String get scrAlpha;

  /// No description provided for @scrStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get scrStatus;

  /// No description provided for @scrTally.
  ///
  /// In en, this message translates to:
  /// **'Tally from vMix'**
  String get scrTally;

  /// No description provided for @scrDisplay.
  ///
  /// In en, this message translates to:
  /// **'Display'**
  String get scrDisplay;

  /// No description provided for @scrNotSent.
  ///
  /// In en, this message translates to:
  /// **'Not sent'**
  String get scrNotSent;

  /// No description provided for @scrSending.
  ///
  /// In en, this message translates to:
  /// **'Sending · {receivers}'**
  String scrSending(String receivers);

  /// No description provided for @scrMonitorOn.
  ///
  /// In en, this message translates to:
  /// **'Monitor {n} connected'**
  String scrMonitorOn(int n);

  /// No description provided for @scrMonitorOff.
  ///
  /// In en, this message translates to:
  /// **'Monitor not connected'**
  String get scrMonitorOff;

  /// No description provided for @scrTallyNone.
  ///
  /// In en, this message translates to:
  /// **'Not reported'**
  String get scrTallyNone;

  /// No description provided for @scrAlphaNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get scrAlphaNone;

  /// No description provided for @scrAlphaStraight.
  ///
  /// In en, this message translates to:
  /// **'Straight'**
  String get scrAlphaStraight;

  /// No description provided for @scrAlphaPremultiplied.
  ///
  /// In en, this message translates to:
  /// **'Premultiplied'**
  String get scrAlphaPremultiplied;

  /// No description provided for @scrKey.
  ///
  /// In en, this message translates to:
  /// **'For a video switcher'**
  String get scrKey;

  /// No description provided for @scrKeyOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get scrKeyOff;

  /// No description provided for @scrKeyBlack.
  ///
  /// In en, this message translates to:
  /// **'Lyrics on black'**
  String get scrKeyBlack;

  /// No description provided for @scrKeyGreen.
  ///
  /// In en, this message translates to:
  /// **'Lyrics on green'**
  String get scrKeyGreen;

  /// No description provided for @scrKeyHint.
  ///
  /// In en, this message translates to:
  /// **'The switcher puts the camera in place of this colour. Backgrounds do not show on this output.'**
  String get scrKeyHint;

  /// No description provided for @scrKeyFill.
  ///
  /// In en, this message translates to:
  /// **'Key and fill'**
  String get scrKeyFill;

  /// No description provided for @scrKeyFillHint.
  ///
  /// In en, this message translates to:
  /// **'The card sends the lyrics on one SDI connector and their key on the other. On an ATEM, enable “Pre Multiplied Key”. Backgrounds do not show on this output.'**
  String get scrKeyFillHint;

  /// No description provided for @scrSdiOff.
  ///
  /// In en, this message translates to:
  /// **'SDI card not connected'**
  String get scrSdiOff;

  /// No description provided for @scrSdiSignal.
  ///
  /// In en, this message translates to:
  /// **'SDI signal: {signal}'**
  String scrSdiSignal(String signal);

  /// No description provided for @scrSdiMissing.
  ///
  /// In en, this message translates to:
  /// **'Connect the card and install Desktop Video from Blackmagic, or choose a different destination.'**
  String get scrSdiMissing;

  /// No description provided for @scrSdiBusy.
  ///
  /// In en, this message translates to:
  /// **'Another program uses this card. Close that program.'**
  String get scrSdiBusy;

  /// No description provided for @scrSdiFormat.
  ///
  /// In en, this message translates to:
  /// **'The card cannot send this size at this frame rate. Choose a different size or frame rate.'**
  String get scrSdiFormat;

  /// No description provided for @scrSdiNoKey.
  ///
  /// In en, this message translates to:
  /// **'This card has only one connector. Choose lyrics on black or green.'**
  String get scrSdiNoKey;

  /// No description provided for @scrAddDisplay.
  ///
  /// In en, this message translates to:
  /// **'Add display output'**
  String get scrAddDisplay;

  /// No description provided for @scrAddOutput.
  ///
  /// In en, this message translates to:
  /// **'Add output'**
  String get scrAddOutput;

  /// No description provided for @scrPresentationScreen.
  ///
  /// In en, this message translates to:
  /// **'Audience'**
  String get scrPresentationScreen;

  /// No description provided for @scrOutputApplied.
  ///
  /// In en, this message translates to:
  /// **'Outputs updated'**
  String get scrOutputApplied;

  /// No description provided for @scrRestore.
  ///
  /// In en, this message translates to:
  /// **'Review the previous settings. Select Apply to restore them.'**
  String get scrRestore;

  /// No description provided for @scrAssign.
  ///
  /// In en, this message translates to:
  /// **'Use Display presets to change the layout'**
  String get scrAssign;

  /// No description provided for @scrLocalOnly.
  ///
  /// In en, this message translates to:
  /// **'Preview this output in Edit. Choose a destination to send it.'**
  String get scrLocalOnly;

  /// No description provided for @scrPrimaryWarning.
  ///
  /// In en, this message translates to:
  /// **'This output can cover the operator window on your main display.'**
  String get scrPrimaryWarning;

  /// No description provided for @scrDraft.
  ///
  /// In en, this message translates to:
  /// **'Unsaved'**
  String get scrDraft;

  /// No description provided for @scrOutputUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo restores a draft. Apply changes the outputs.'**
  String get scrOutputUndo;

  /// No description provided for @scrOmtLimit.
  ///
  /// In en, this message translates to:
  /// **'OMT supports up to 3840 × 2160'**
  String get scrOmtLimit;

  /// No description provided for @scrWidthStep.
  ///
  /// In en, this message translates to:
  /// **'Use a multiple of 4'**
  String get scrWidthStep;

  /// No description provided for @scrRole.
  ///
  /// In en, this message translates to:
  /// **'Output type'**
  String get scrRole;

  /// No description provided for @scrReconnect.
  ///
  /// In en, this message translates to:
  /// **'Connect the monitor or choose a different destination.'**
  String get scrReconnect;

  /// No description provided for @scrNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a screen name'**
  String get scrNameRequired;

  /// No description provided for @scrDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Another screen uses this name.'**
  String get scrDuplicate;

  /// No description provided for @scrNoDestination.
  ///
  /// In en, this message translates to:
  /// **'Preview only'**
  String get scrNoDestination;

  /// No description provided for @scrRemoveOutput.
  ///
  /// In en, this message translates to:
  /// **'Remove output'**
  String get scrRemoveOutput;

  /// No description provided for @scrAdvancedOutput.
  ///
  /// In en, this message translates to:
  /// **'Advanced settings'**
  String get scrAdvancedOutput;

  /// No description provided for @scrPixelWidth.
  ///
  /// In en, this message translates to:
  /// **'Width (px)'**
  String get scrPixelWidth;

  /// No description provided for @scrPixelHeight.
  ///
  /// In en, this message translates to:
  /// **'Height (px)'**
  String get scrPixelHeight;

  /// No description provided for @scrDimensionRange.
  ///
  /// In en, this message translates to:
  /// **'Enter a value from 16 to {max}'**
  String scrDimensionRange(int max);

  /// No description provided for @scrRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get scrRemove;

  /// No description provided for @scrName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get scrName;

  /// No description provided for @scrMonitor.
  ///
  /// In en, this message translates to:
  /// **'Monitor'**
  String get scrMonitor;

  /// No description provided for @scrSize.
  ///
  /// In en, this message translates to:
  /// **'Resolution'**
  String get scrSize;

  /// No description provided for @scrIsStage.
  ///
  /// In en, this message translates to:
  /// **'Stage'**
  String get scrIsStage;

  /// No description provided for @scrLooks.
  ///
  /// In en, this message translates to:
  /// **'Display presets'**
  String get scrLooks;

  /// No description provided for @scrLooksBody.
  ///
  /// In en, this message translates to:
  /// **'Choose layers for each output'**
  String get scrLooksBody;

  /// No description provided for @scrSlides.
  ///
  /// In en, this message translates to:
  /// **'Slide'**
  String get scrSlides;

  /// No description provided for @scrBackground.
  ///
  /// In en, this message translates to:
  /// **'Background'**
  String get scrBackground;

  /// No description provided for @scrMessages.
  ///
  /// In en, this message translates to:
  /// **'Messages'**
  String get scrMessages;

  /// No description provided for @scrAnnouncements.
  ///
  /// In en, this message translates to:
  /// **'Announcements'**
  String get scrAnnouncements;

  /// No description provided for @scrLiveVideo.
  ///
  /// In en, this message translates to:
  /// **'Live video'**
  String get scrLiveVideo;

  /// No description provided for @scrThemed.
  ///
  /// In en, this message translates to:
  /// **'A theme slide restyles this screen\'s slides (a lower third, for example)'**
  String get scrThemed;

  /// No description provided for @scrTextBehind.
  ///
  /// In en, this message translates to:
  /// **'Behind lyric text'**
  String get scrTextBehind;

  /// No description provided for @scrBackdropSlide.
  ///
  /// In en, this message translates to:
  /// **'Follow the slide'**
  String get scrBackdropSlide;

  /// No description provided for @scrBackdropSoften.
  ///
  /// In en, this message translates to:
  /// **'Softened background'**
  String get scrBackdropSoften;

  /// No description provided for @scrEntrance.
  ///
  /// In en, this message translates to:
  /// **'Text animation'**
  String get scrEntrance;

  /// No description provided for @scrEntranceNone.
  ///
  /// In en, this message translates to:
  /// **'Use the slide transition'**
  String get scrEntranceNone;

  /// No description provided for @scrEntranceFade.
  ///
  /// In en, this message translates to:
  /// **'Fade'**
  String get scrEntranceFade;

  /// No description provided for @scrEntranceRise.
  ///
  /// In en, this message translates to:
  /// **'Rise'**
  String get scrEntranceRise;

  /// No description provided for @scrEntranceLines.
  ///
  /// In en, this message translates to:
  /// **'Line by line'**
  String get scrEntranceLines;

  /// No description provided for @scrEntranceWords.
  ///
  /// In en, this message translates to:
  /// **'Word by word'**
  String get scrEntranceWords;

  /// No description provided for @scrEntranceCharacters.
  ///
  /// In en, this message translates to:
  /// **'Character by character'**
  String get scrEntranceCharacters;

  /// No description provided for @scrEntrancePreview.
  ///
  /// In en, this message translates to:
  /// **'Preview animation'**
  String get scrEntrancePreview;

  /// No description provided for @scrEntranceDuration.
  ///
  /// In en, this message translates to:
  /// **'Duration (s)'**
  String get scrEntranceDuration;

  /// No description provided for @scrEntranceOrder.
  ///
  /// In en, this message translates to:
  /// **'Direction'**
  String get scrEntranceOrder;

  /// No description provided for @scrEntranceStart.
  ///
  /// In en, this message translates to:
  /// **'From start'**
  String get scrEntranceStart;

  /// No description provided for @scrEntranceCenter.
  ///
  /// In en, this message translates to:
  /// **'From center'**
  String get scrEntranceCenter;

  /// No description provided for @scrEntranceEnd.
  ///
  /// In en, this message translates to:
  /// **'From end'**
  String get scrEntranceEnd;

  /// No description provided for @scrEntranceAfter.
  ///
  /// In en, this message translates to:
  /// **'After entry'**
  String get scrEntranceAfter;

  /// No description provided for @scrEntranceStill.
  ///
  /// In en, this message translates to:
  /// **'Still'**
  String get scrEntranceStill;

  /// No description provided for @scrEntranceGrow.
  ///
  /// In en, this message translates to:
  /// **'Grow'**
  String get scrEntranceGrow;

  /// No description provided for @scrEntranceShrink.
  ///
  /// In en, this message translates to:
  /// **'Shrink'**
  String get scrEntranceShrink;

  /// No description provided for @scrEntranceUp.
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get scrEntranceUp;

  /// No description provided for @scrEntranceDown.
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get scrEntranceDown;

  /// No description provided for @scrEntranceAmount.
  ///
  /// In en, this message translates to:
  /// **'Intensity'**
  String get scrEntranceAmount;

  /// No description provided for @scrEntranceSubtle.
  ///
  /// In en, this message translates to:
  /// **'Subtle'**
  String get scrEntranceSubtle;

  /// No description provided for @scrEntranceStandard.
  ///
  /// In en, this message translates to:
  /// **'Moderate'**
  String get scrEntranceStandard;

  /// No description provided for @scrEntranceDramatic.
  ///
  /// In en, this message translates to:
  /// **'Strong'**
  String get scrEntranceDramatic;

  /// No description provided for @scrEntranceReset.
  ///
  /// In en, this message translates to:
  /// **'Reset duration and motion'**
  String get scrEntranceReset;

  /// No description provided for @scrEntranceDefault.
  ///
  /// In en, this message translates to:
  /// **'Use as the default for all lyrics'**
  String get scrEntranceDefault;

  /// No description provided for @scrEntranceInherit.
  ///
  /// In en, this message translates to:
  /// **'Song default'**
  String get scrEntranceInherit;

  /// No description provided for @scrEntranceOff.
  ///
  /// In en, this message translates to:
  /// **'No text animation'**
  String get scrEntranceOff;

  /// No description provided for @scrEntranceMore.
  ///
  /// In en, this message translates to:
  /// **'Direction and motion'**
  String get scrEntranceMore;

  /// No description provided for @lyricsLibraryScope.
  ///
  /// In en, this message translates to:
  /// **'Library lyrics'**
  String get lyricsLibraryScope;

  /// No description provided for @lyricsSharedScope.
  ///
  /// In en, this message translates to:
  /// **'Lyrics for all cards'**
  String get lyricsSharedScope;

  /// No description provided for @lyricSourceName.
  ///
  /// In en, this message translates to:
  /// **'Song title in the library'**
  String get lyricSourceName;

  /// No description provided for @lyricSourceHint.
  ///
  /// In en, this message translates to:
  /// **'Changes here apply to every use of this song'**
  String get lyricSourceHint;

  /// No description provided for @lyricNotInOrder.
  ///
  /// In en, this message translates to:
  /// **'This part is outside the song order'**
  String get lyricNotInOrder;

  /// No description provided for @scrLookBackground.
  ///
  /// In en, this message translates to:
  /// **'Default background'**
  String get scrLookBackground;

  /// No description provided for @scrLookBackgroundHint.
  ///
  /// In en, this message translates to:
  /// **'Appears if no background is on air. Press F3 to clear it.'**
  String get scrLookBackgroundHint;

  /// No description provided for @scrNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get scrNone;

  /// No description provided for @scrRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get scrRename;

  /// No description provided for @scrNewName.
  ///
  /// In en, this message translates to:
  /// **'New name'**
  String get scrNewName;

  /// No description provided for @scrRenameHint.
  ///
  /// In en, this message translates to:
  /// **'Slides that use this preset follow the new name'**
  String get scrRenameHint;

  /// No description provided for @scrStageRenameHint.
  ///
  /// In en, this message translates to:
  /// **'Slides, Stage outputs and automatic settings follow the new name'**
  String get scrStageRenameHint;

  /// No description provided for @scrNameTaken.
  ///
  /// In en, this message translates to:
  /// **'A preset named “{name}” already exists.'**
  String scrNameTaken(String name);

  /// No description provided for @scrStageNameTaken.
  ///
  /// In en, this message translates to:
  /// **'Stage layout {name} already exists. Choose another name.'**
  String scrStageNameTaken(String name);

  /// No description provided for @scrStageLayouts.
  ///
  /// In en, this message translates to:
  /// **'Stage layouts'**
  String get scrStageLayouts;

  /// No description provided for @scrStartLayout.
  ///
  /// In en, this message translates to:
  /// **'Layout at start'**
  String get scrStartLayout;

  /// No description provided for @scrNoLooks.
  ///
  /// In en, this message translates to:
  /// **'No display presets in this library'**
  String get scrNoLooks;

  /// No description provided for @healthTitle.
  ///
  /// In en, this message translates to:
  /// **'System health'**
  String get healthTitle;

  /// No description provided for @healthChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking'**
  String get healthChecking;

  /// No description provided for @healthNothing.
  ///
  /// In en, this message translates to:
  /// **'Nothing to fix'**
  String get healthNothing;

  /// No description provided for @healthCount.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 issue} other{{n} issues}}'**
  String healthCount(int n);

  /// No description provided for @healthApplySafe.
  ///
  /// In en, this message translates to:
  /// **'Apply safe fixes ({n})'**
  String healthApplySafe(int n);

  /// No description provided for @healthApplySafeTip.
  ///
  /// In en, this message translates to:
  /// **'Safe fixes keep live outputs and the stream unchanged'**
  String get healthApplySafeTip;

  /// No description provided for @healthCheckAgain.
  ///
  /// In en, this message translates to:
  /// **'Recheck system'**
  String get healthCheckAgain;

  /// No description provided for @healthCheckedAt.
  ///
  /// In en, this message translates to:
  /// **'Checked at {time}'**
  String healthCheckedAt(String time);

  /// No description provided for @healthSetRate.
  ///
  /// In en, this message translates to:
  /// **'Set {app} to {rate} FPS'**
  String healthSetRate(String app, String rate);

  /// No description provided for @healthSwitchSource.
  ///
  /// In en, this message translates to:
  /// **'Switch {app} source'**
  String healthSwitchSource(String app);

  /// No description provided for @healthNotCheckedCount.
  ///
  /// In en, this message translates to:
  /// **'Not checked ({n})'**
  String healthNotCheckedCount(int n);

  /// No description provided for @healthCheckUnavailable.
  ///
  /// In en, this message translates to:
  /// **'myPresenter cannot read this check result.'**
  String get healthCheckUnavailable;

  /// No description provided for @healthUndoIfAvailable.
  ///
  /// In en, this message translates to:
  /// **'If you can reverse the fix, Undo appears.'**
  String get healthUndoIfAvailable;

  /// No description provided for @healthApply.
  ///
  /// In en, this message translates to:
  /// **'Apply fix'**
  String get healthApply;

  /// No description provided for @healthSteps.
  ///
  /// In en, this message translates to:
  /// **'Show steps'**
  String get healthSteps;

  /// No description provided for @healthFixed.
  ///
  /// In en, this message translates to:
  /// **'Fixed'**
  String get healthFixed;

  /// No description provided for @healthPreviousFinding.
  ///
  /// In en, this message translates to:
  /// **'Before the fix\n“{title}”'**
  String healthPreviousFinding(String title);

  /// No description provided for @healthFixedFrameRate.
  ///
  /// In en, this message translates to:
  /// **'The frame rate changed from {actual} FPS to {expected} FPS'**
  String healthFixedFrameRate(String actual, String expected);

  /// No description provided for @healthFixedAt.
  ///
  /// In en, this message translates to:
  /// **'Applied at {time}'**
  String healthFixedAt(String time);

  /// No description provided for @healthWaitObs.
  ///
  /// In en, this message translates to:
  /// **'Approved. The fix starts when OBS stops streaming and recording.'**
  String get healthWaitObs;

  /// No description provided for @healthWaitVmix.
  ///
  /// In en, this message translates to:
  /// **'Approved. The fix starts when this vMix input goes off air.'**
  String get healthWaitVmix;

  /// No description provided for @healthWaitLive.
  ///
  /// In en, this message translates to:
  /// **'Approved. The fix starts when Live ends and nothing is on air.'**
  String get healthWaitLive;

  /// No description provided for @healthFailed.
  ///
  /// In en, this message translates to:
  /// **'Not fixed: {why}'**
  String healthFailed(String why);

  /// No description provided for @healthRestartObs.
  ///
  /// In en, this message translates to:
  /// **'Saved in OBS. It applies when OBS starts again.'**
  String get healthRestartObs;

  /// No description provided for @healthCritical.
  ///
  /// In en, this message translates to:
  /// **'Critical'**
  String get healthCritical;

  /// No description provided for @healthWarning.
  ///
  /// In en, this message translates to:
  /// **'Warning'**
  String get healthWarning;

  /// No description provided for @healthSuggestion.
  ///
  /// In en, this message translates to:
  /// **'Suggestion'**
  String get healthSuggestion;

  /// No description provided for @healthStreamAdvice.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 OBS streaming suggestion} other{{n} OBS streaming suggestions}}'**
  String healthStreamAdvice(int n);

  /// No description provided for @healthStreamScope.
  ///
  /// In en, this message translates to:
  /// **'These settings are from the saved OBS profile. They have no effect on the LED wall or the system score.'**
  String get healthStreamScope;

  /// No description provided for @healthProfileAudio.
  ///
  /// In en, this message translates to:
  /// **'Saved OBS profile {actual} kHz · NDI audio {expected} kHz'**
  String healthProfileAudio(String actual, String expected);

  /// No description provided for @healthProfileColor.
  ///
  /// In en, this message translates to:
  /// **'Saved OBS profile {actual} · Stream {expected}'**
  String healthProfileColor(String actual, String expected);

  /// No description provided for @healthProfileEncoder.
  ///
  /// In en, this message translates to:
  /// **'The OBS profile uses the CPU for streaming ({actual}).'**
  String healthProfileEncoder(String actual);

  /// No description provided for @healthProfileEncoderSteps.
  ///
  /// In en, this message translates to:
  /// **'In OBS, open Settings > Output.\nCheck the available video encoders.\nIf NVIDIA NVENC H.264 is available, test it before the service.'**
  String get healthProfileEncoderSteps;

  /// No description provided for @healthNotSetUp.
  ///
  /// In en, this message translates to:
  /// **'{app}: not set up'**
  String healthNotSetUp(String app);

  /// No description provided for @healthNoAnswer.
  ///
  /// In en, this message translates to:
  /// **'{app}: no answer'**
  String healthNoAnswer(String app);

  /// No description provided for @healthNoReport.
  ///
  /// In en, this message translates to:
  /// **'Check failed. {why}'**
  String healthNoReport(String why);

  /// No description provided for @healthNetwork.
  ///
  /// In en, this message translates to:
  /// **'Network'**
  String get healthNetwork;

  /// No description provided for @healthSavedProfile.
  ///
  /// In en, this message translates to:
  /// **'Saved OBS profile · {rate} FPS'**
  String healthSavedProfile(String rate);

  /// No description provided for @healthProfileRate.
  ///
  /// In en, this message translates to:
  /// **'The saved OBS profile uses {actual} FPS. myPresenter sends {expected} FPS.'**
  String healthProfileRate(String actual, String expected);

  /// No description provided for @healthProfileMaster.
  ///
  /// In en, this message translates to:
  /// **'Saved OBS profile {actual} FPS · vMix {expected} FPS'**
  String healthProfileMaster(String actual, String expected);

  /// No description provided for @healthProfileRateEffect.
  ///
  /// In en, this message translates to:
  /// **'If you use this profile, moving text and video can stutter.'**
  String get healthProfileRateEffect;

  /// No description provided for @healthProfileRateSteps.
  ///
  /// In en, this message translates to:
  /// **'In OBS, open Settings > Video.\nSet the frame rate to {expected} FPS.\nSelect OK.'**
  String healthProfileRateSteps(String expected);

  /// No description provided for @healthKeyframe.
  ///
  /// In en, this message translates to:
  /// **'The OBS keyframe interval is {actual} s. YouTube recommends {expected} s.'**
  String healthKeyframe(String actual, String expected);

  /// No description provided for @healthKeyframeEffect.
  ///
  /// In en, this message translates to:
  /// **'The interval affects streaming. It does not change the delay on the LED wall.'**
  String get healthKeyframeEffect;

  /// No description provided for @healthKeyframeSteps.
  ///
  /// In en, this message translates to:
  /// **'In OBS, open Settings > Output.\nSelect Streaming.\nSet Keyframe Interval to {expected} s.\nSelect OK.'**
  String healthKeyframeSteps(String expected);

  /// No description provided for @healthFrameRate.
  ///
  /// In en, this message translates to:
  /// **'OBS runs at {actual} FPS. The vMix setting is {expected} FPS.'**
  String healthFrameRate(String actual, String expected);

  /// No description provided for @healthFrameRateEffect.
  ///
  /// In en, this message translates to:
  /// **'OBS repeats or drops a frame at intervals. Moving lyrics and video can stutter on the stream.'**
  String get healthFrameRateEffect;

  /// No description provided for @healthFrameRateFix.
  ///
  /// In en, this message translates to:
  /// **'Set OBS to {expected} FPS, the same as vMix'**
  String healthFrameRateFix(String expected);

  /// No description provided for @healthFrameRateOwn.
  ///
  /// In en, this message translates to:
  /// **'myPresenter sends {actual} FPS. The vMix setting is {expected} FPS.'**
  String healthFrameRateOwn(String actual, String expected);

  /// No description provided for @healthFrameRateOwnEffect.
  ///
  /// In en, this message translates to:
  /// **'vMix repeats or skips frames. Lyrics can stutter on the LED wall and the stream.'**
  String get healthFrameRateOwnEffect;

  /// No description provided for @healthFrameRateOwnFix.
  ///
  /// In en, this message translates to:
  /// **'Set myPresenter outputs to {expected} FPS. The change takes effect immediately.'**
  String healthFrameRateOwnFix(String expected);

  /// No description provided for @healthFrameRateVmix.
  ///
  /// In en, this message translates to:
  /// **'Can’t read the vMix frame rate. Match myPresenter and OBS to Master Frame Rate in vMix Settings > Display.'**
  String get healthFrameRateVmix;

  /// No description provided for @healthResolution.
  ///
  /// In en, this message translates to:
  /// **'The OBS canvas is {actual}. {subject} sends {expected}.'**
  String healthResolution(String subject, String actual, String expected);

  /// No description provided for @healthResolutionEffect.
  ///
  /// In en, this message translates to:
  /// **'OBS scales the picture. Lyrics on the stream are less sharp.'**
  String get healthResolutionEffect;

  /// No description provided for @healthResolutionSteps.
  ///
  /// In en, this message translates to:
  /// **'In OBS, open Settings, then Video.\nSet Base (Canvas) Resolution to {expected}.\nSelect OK.\nCheck each scene. Sources can move when the canvas changes.'**
  String healthResolutionSteps(String expected);

  /// No description provided for @healthResolutionVmix.
  ///
  /// In en, this message translates to:
  /// **'{subject} sends {actual}. vMix runs at {expected}.'**
  String healthResolutionVmix(String subject, String actual, String expected);

  /// No description provided for @healthResolutionVmixEffect.
  ///
  /// In en, this message translates to:
  /// **'vMix scales the picture. Lyrics on the LED wall are less sharp.'**
  String get healthResolutionVmixEffect;

  /// No description provided for @healthResolutionVmixSteps.
  ///
  /// In en, this message translates to:
  /// **'In Edit, open Outputs.\nSelect {subject}.\nSet Resolution to {expected}. For other resolutions, enter the width and height in Advanced settings.\nSelect Apply. The output changes immediately.'**
  String healthResolutionVmixSteps(String subject, String expected);

  /// No description provided for @healthBandwidth.
  ///
  /// In en, this message translates to:
  /// **'The OBS source {subject} receives NDI at {actual} bandwidth.'**
  String healthBandwidth(String subject, String actual);

  /// No description provided for @healthBandwidthEffect.
  ///
  /// In en, this message translates to:
  /// **'OBS gets a small preview picture. Lyrics on the stream are blurred.'**
  String get healthBandwidthEffect;

  /// No description provided for @healthBandwidthFix.
  ///
  /// In en, this message translates to:
  /// **'Set its bandwidth to {expected}'**
  String healthBandwidthFix(String expected);

  /// No description provided for @healthSourceObs.
  ///
  /// In en, this message translates to:
  /// **'OBS receives {actual} in {subject}. It does not receive myPresenter.'**
  String healthSourceObs(String subject, String actual);

  /// No description provided for @healthSourceObsEffect.
  ///
  /// In en, this message translates to:
  /// **'myPresenter\'s slides do not reach the stream.'**
  String get healthSourceObsEffect;

  /// No description provided for @healthSourceVmix.
  ///
  /// In en, this message translates to:
  /// **'vMix receives {actual} in input {subject}. It does not receive myPresenter.'**
  String healthSourceVmix(String subject, String actual);

  /// No description provided for @healthSourceVmixEffect.
  ///
  /// In en, this message translates to:
  /// **'myPresenter\'s slides do not reach the LED wall.'**
  String get healthSourceVmixEffect;

  /// No description provided for @healthSourceFix.
  ///
  /// In en, this message translates to:
  /// **'Switch to {expected}. Do this when myPresenter replaces ProPresenter.'**
  String healthSourceFix(String expected);

  /// No description provided for @healthLatency.
  ///
  /// In en, this message translates to:
  /// **'The OBS source {subject} uses latency mode {actual}.'**
  String healthLatency(String subject, String actual);

  /// No description provided for @healthLatencyEffect.
  ///
  /// In en, this message translates to:
  /// **'With a small buffer, the picture can stutter when the network is busy.'**
  String get healthLatencyEffect;

  /// No description provided for @healthSync.
  ///
  /// In en, this message translates to:
  /// **'The OBS source {subject} uses sync {actual}.'**
  String healthSync(String subject, String actual);

  /// No description provided for @healthSyncEffect.
  ///
  /// In en, this message translates to:
  /// **'Lyrics can come early or late against the other pictures. myPresenter sends its frame clock for Source Timing.'**
  String get healthSyncEffect;

  /// No description provided for @healthSetTo.
  ///
  /// In en, this message translates to:
  /// **'Use {expected}'**
  String healthSetTo(String expected);

  /// No description provided for @healthEncoder.
  ///
  /// In en, this message translates to:
  /// **'OBS encodes the stream on the processor ({actual}).'**
  String healthEncoder(String actual);

  /// No description provided for @healthEncoderEffect.
  ///
  /// In en, this message translates to:
  /// **'The processor can fall behind. Then OBS skips frames and the stream stutters.'**
  String get healthEncoderEffect;

  /// No description provided for @healthEncoderSteps.
  ///
  /// In en, this message translates to:
  /// **'Install NVIDIA Studio driver {expected} or later on the OBS computer.\nRestart the computer.\nIn OBS, open Settings > Output.\nSet Video Encoder to NVIDIA NVENC H.264.\nSelect OK.'**
  String healthEncoderSteps(String expected);

  /// No description provided for @healthEncoderUnknown.
  ///
  /// In en, this message translates to:
  /// **'NVENC status unknown. If Help > Log Files > View Current Log in OBS shows “NVENC” and “outdated_driver”, install NVIDIA driver {expected} or later.'**
  String healthEncoderUnknown(String expected);

  /// No description provided for @healthBitrate.
  ///
  /// In en, this message translates to:
  /// **'OBS bitrate is {actual} Mbit/s. YouTube recommends {expected} Mbit/s for this picture size and frame rate.'**
  String healthBitrate(String actual, String expected);

  /// No description provided for @healthBitrateEffect.
  ///
  /// In en, this message translates to:
  /// **'Fast movement and small text can look blocky on YouTube.'**
  String get healthBitrateEffect;

  /// No description provided for @healthBitrateFix.
  ///
  /// In en, this message translates to:
  /// **'Set the video bitrate to {expected} Mbit/s. First make sure that the upload speed is {upload} Mbit/s or more.'**
  String healthBitrateFix(String expected, String upload);

  /// No description provided for @healthBitrateSteps.
  ///
  /// In en, this message translates to:
  /// **'Make sure that the upload speed is {upload} Mbit/s or more.\nIn OBS, open Settings, then Output.\nSet Bitrate to {kbps} kbps.\nSelect OK.'**
  String healthBitrateSteps(String upload, String kbps);

  /// No description provided for @healthBitrateUnknown.
  ///
  /// In en, this message translates to:
  /// **'myPresenter measures bitrate while OBS streams with Advanced output settings. YouTube recommends {expected} Mbit/s.'**
  String healthBitrateUnknown(String expected);

  /// No description provided for @healthKeyframeUnknown.
  ///
  /// In en, this message translates to:
  /// **'OBS doesn’t report the keyframe interval. YouTube recommends {expected} s, and OBS uses 2 s in Simple mode with YouTube selected.'**
  String healthKeyframeUnknown(String expected);

  /// No description provided for @healthRateObs.
  ///
  /// In en, this message translates to:
  /// **'OBS mixes sound at {actual} kHz. NDI sound is {expected} kHz.'**
  String healthRateObs(String actual, String expected);

  /// No description provided for @healthRateObsEffect.
  ///
  /// In en, this message translates to:
  /// **'OBS converts all sound. This adds a small delay and can lower the quality.'**
  String get healthRateObsEffect;

  /// No description provided for @healthRateObsFix.
  ///
  /// In en, this message translates to:
  /// **'Set OBS to {expected} kHz. OBS uses it after it starts again.'**
  String healthRateObsFix(String expected);

  /// No description provided for @healthRateVmix.
  ///
  /// In en, this message translates to:
  /// **'vMix mixes sound at {actual} kHz. myPresenter sends {expected} kHz.'**
  String healthRateVmix(String actual, String expected);

  /// No description provided for @healthRateVmixEffect.
  ///
  /// In en, this message translates to:
  /// **'vMix converts the sound of myPresenter. This adds a small delay and can lower the quality.'**
  String get healthRateVmixEffect;

  /// No description provided for @healthRateVmixSteps.
  ///
  /// In en, this message translates to:
  /// **'In vMix, open Settings.\nSet the audio sample rate to {hz} Hz.\nSelect OK.'**
  String healthRateVmixSteps(String hz);

  /// No description provided for @healthRateOwn.
  ///
  /// In en, this message translates to:
  /// **'{subject} uses {actual} kHz.'**
  String healthRateOwn(String subject, String actual);

  /// No description provided for @healthRateOwnEffect.
  ///
  /// In en, this message translates to:
  /// **'The computer converts the {expected} kHz audio from myPresenter.'**
  String healthRateOwnEffect(String expected);

  /// No description provided for @healthRateOwnStepsMac.
  ///
  /// In en, this message translates to:
  /// **'Open Audio MIDI Setup.\nSelect {subject}.\nSet Format to {hz} Hz.'**
  String healthRateOwnStepsMac(String subject, String hz);

  /// No description provided for @healthRateOwnSteps.
  ///
  /// In en, this message translates to:
  /// **'Open Windows Settings, then System, then Sound.\nSelect {subject}.\nSet Format to {hz} Hz.'**
  String healthRateOwnSteps(String subject, String hz);

  /// No description provided for @healthColourObs.
  ///
  /// In en, this message translates to:
  /// **'OBS uses color {actual}. The stream needs {expected}.'**
  String healthColourObs(String actual, String expected);

  /// No description provided for @healthColourSource.
  ///
  /// In en, this message translates to:
  /// **'The OBS source {subject} reads NDI as {actual}. myPresenter sends {expected}.'**
  String healthColourSource(String subject, String actual, String expected);

  /// No description provided for @healthColourEffect.
  ///
  /// In en, this message translates to:
  /// **'Colors and blacks on YouTube can look wrong.'**
  String get healthColourEffect;

  /// No description provided for @healthSkipped.
  ///
  /// In en, this message translates to:
  /// **'OBS skipped {actual}% of the stream frames in the last minute.'**
  String healthSkipped(String actual);

  /// No description provided for @healthSkippedEffect.
  ///
  /// In en, this message translates to:
  /// **'The stream stutters.'**
  String get healthSkippedEffect;

  /// No description provided for @healthSkippedSteps.
  ///
  /// In en, this message translates to:
  /// **'Check CPU usage in OBS.\nIf usage is high, use the NVIDIA encoder.\nYou can also select a faster Encoder Preset or decrease the bitrate.'**
  String get healthSkippedSteps;

  /// No description provided for @healthCongestion.
  ///
  /// In en, this message translates to:
  /// **'The upload is too slow for the stream. Congestion is {actual}%.'**
  String healthCongestion(String actual);

  /// No description provided for @healthCongestionEffect.
  ///
  /// In en, this message translates to:
  /// **'OBS drops frames. Viewers see the stream stutter.'**
  String get healthCongestionEffect;

  /// No description provided for @healthCongestionSteps.
  ///
  /// In en, this message translates to:
  /// **'Stop other uploads on the church network.\nConnect the OBS computer with a cable, not Wi-Fi.\nIf it continues, set a lower bitrate.'**
  String get healthCongestionSteps;

  /// No description provided for @healthBooth.
  ///
  /// In en, this message translates to:
  /// **'Computer performance'**
  String get healthBooth;

  /// No description provided for @healthDetails.
  ///
  /// In en, this message translates to:
  /// **'Technical details'**
  String get healthDetails;

  /// No description provided for @healthDetailsTip.
  ///
  /// In en, this message translates to:
  /// **'Technical details. Shows the connections, the load on the computer and what the check cannot read. Select again to hide them.'**
  String get healthDetailsTip;

  /// No description provided for @healthLinkDetail.
  ///
  /// In en, this message translates to:
  /// **'{subject}: {actual} Mbit/s. NDI needs about 125 Mbit/s for each 1080p screen.'**
  String healthLinkDetail(String subject, String actual);

  /// No description provided for @healthAlphaDetail.
  ///
  /// In en, this message translates to:
  /// **'{subject}: alpha is off. vMix and OBS use alpha to key the text.'**
  String healthAlphaDetail(String subject);

  /// No description provided for @healthDisplays.
  ///
  /// In en, this message translates to:
  /// **'Displays'**
  String get healthDisplays;

  /// No description provided for @healthDisplayLimit.
  ///
  /// In en, this message translates to:
  /// **'The computer reports the connection status. Check the picture on each screen.'**
  String get healthDisplayLimit;

  /// No description provided for @healthDisplayFailed.
  ///
  /// In en, this message translates to:
  /// **'Output unavailable'**
  String get healthDisplayFailed;

  /// No description provided for @healthDisplayMissing.
  ///
  /// In en, this message translates to:
  /// **'The monitor for {screen} is disconnected'**
  String healthDisplayMissing(String screen);

  /// No description provided for @healthDisplayWindow.
  ///
  /// In en, this message translates to:
  /// **'Could not open the output for {screen}'**
  String healthDisplayWindow(String screen);

  /// No description provided for @healthDisplayEffect.
  ///
  /// In en, this message translates to:
  /// **'The selected monitor has no picture from myPresenter. The output assignment stays the same.'**
  String get healthDisplayEffect;

  /// No description provided for @healthDisplaySteps.
  ///
  /// In en, this message translates to:
  /// **'Make sure the projector or monitor is on.\nCheck the cable and input.\nWait for the computer to detect the display.\nCheck the picture on the screen.'**
  String get healthDisplaySteps;

  /// No description provided for @healthDisplayWindowSteps.
  ///
  /// In en, this message translates to:
  /// **'Check the display settings on this computer.\nWhen the service is over, restart myPresenter.\nCheck the picture on the screen.'**
  String get healthDisplayWindowSteps;

  /// No description provided for @healthSdi.
  ///
  /// In en, this message translates to:
  /// **'No SDI picture for {screen}'**
  String healthSdi(String screen);

  /// No description provided for @healthSdiEffect.
  ///
  /// In en, this message translates to:
  /// **'The video switcher gets no picture from this output. The output assignment stays the same.'**
  String get healthSdiEffect;

  /// No description provided for @healthSdiCardSteps.
  ///
  /// In en, this message translates to:
  /// **'Check the cable of the SDI card.\nInstall Desktop Video from Blackmagic and restart the computer.\nCheck the picture on the switcher.'**
  String get healthSdiCardSteps;

  /// No description provided for @healthSdiBusySteps.
  ///
  /// In en, this message translates to:
  /// **'Close the program that uses the card, for example OBS or Media Express.\nCheck the picture on the switcher.'**
  String get healthSdiBusySteps;

  /// No description provided for @healthSdiFormatSteps.
  ///
  /// In en, this message translates to:
  /// **'Open Outputs and select this output.\nSelect a size and a frame rate that the card can send.\nSelect Apply.\nCheck the picture on the switcher.'**
  String get healthSdiFormatSteps;

  /// No description provided for @healthSdiKeySteps.
  ///
  /// In en, this message translates to:
  /// **'Open Outputs and select this output.\nAt “For a video switcher”, select lyrics on black or green.\nSelect Apply.\nCheck the picture on the switcher.'**
  String get healthSdiKeySteps;

  /// No description provided for @healthGraphics.
  ///
  /// In en, this message translates to:
  /// **'Graphics'**
  String get healthGraphics;

  /// No description provided for @healthProcessor.
  ///
  /// In en, this message translates to:
  /// **'Software rendering'**
  String get healthProcessor;

  /// No description provided for @healthGpuReady.
  ///
  /// In en, this message translates to:
  /// **'Hardware video decoding available'**
  String get healthGpuReady;

  /// No description provided for @healthGpuInactive.
  ///
  /// In en, this message translates to:
  /// **'Hardware video decoding inactive'**
  String get healthGpuInactive;

  /// No description provided for @healthGraphicsCache.
  ///
  /// In en, this message translates to:
  /// **'Image and layer cache · {size} MiB'**
  String healthGraphicsCache(String size);

  /// No description provided for @healthFrameTime.
  ///
  /// In en, this message translates to:
  /// **'Frame time'**
  String get healthFrameTime;

  /// No description provided for @healthFrameP99.
  ///
  /// In en, this message translates to:
  /// **'99% of frames within {work} ms · target {budget} ms'**
  String healthFrameP99(String work, String budget);

  /// No description provided for @healthFrameCount.
  ///
  /// In en, this message translates to:
  /// **'{frames} processed · {missed} skipped'**
  String healthFrameCount(String frames, String missed);

  /// No description provided for @healthFrameTip.
  ///
  /// In en, this message translates to:
  /// **'Time in myPresenter, excluding the mixer and display'**
  String get healthFrameTip;

  /// No description provided for @healthProfileSource.
  ///
  /// In en, this message translates to:
  /// **'Saved OBS profile'**
  String get healthProfileSource;

  /// No description provided for @healthRates.
  ///
  /// In en, this message translates to:
  /// **'Frame rate'**
  String get healthRates;

  /// No description provided for @healthAppRate.
  ///
  /// In en, this message translates to:
  /// **'{app} {rate} FPS'**
  String healthAppRate(String app, String rate);

  /// No description provided for @healthSavedRates.
  ///
  /// In en, this message translates to:
  /// **'From settings · {rates}'**
  String healthSavedRates(String rates);

  /// No description provided for @healthInputRate.
  ///
  /// In en, this message translates to:
  /// **'OBS runs at {actual} FPS. The active myPresenter input sends {expected} FPS.'**
  String healthInputRate(String actual, String expected);

  /// No description provided for @healthInputEffect.
  ///
  /// In en, this message translates to:
  /// **'Moving lyrics and video can stutter in OBS.'**
  String get healthInputEffect;

  /// No description provided for @healthInputSteps.
  ///
  /// In en, this message translates to:
  /// **'Before the event, check the screen frame rate in myPresenter.\nIn OBS, open Settings > Video.\nIf both applications use the same video path, match their frame rates before rehearsal.'**
  String get healthInputSteps;

  /// No description provided for @healthFramePeak.
  ///
  /// In en, this message translates to:
  /// **'Slowest frame {peak} ms'**
  String healthFramePeak(String peak);

  /// No description provided for @healthFrameReadback.
  ///
  /// In en, this message translates to:
  /// **'Slowest frame {peak} ms, including {copy} ms to read the picture from the GPU.'**
  String healthFrameReadback(String peak, String copy);

  /// No description provided for @healthRenderTitle.
  ///
  /// In en, this message translates to:
  /// **'OBS rendering'**
  String get healthRenderTitle;

  /// No description provided for @healthRenderCount.
  ///
  /// In en, this message translates to:
  /// **'{missed} of {total} frames missed in {seconds} seconds'**
  String healthRenderCount(String missed, String total, String seconds);

  /// No description provided for @healthRenderLag.
  ///
  /// In en, this message translates to:
  /// **'OBS could not render {actual}% of frames in time.'**
  String healthRenderLag(String actual);

  /// No description provided for @healthRenderEffect.
  ///
  /// In en, this message translates to:
  /// **'The LED picture can stutter even when streaming is off.'**
  String get healthRenderEffect;

  /// No description provided for @healthRenderSteps.
  ///
  /// In en, this message translates to:
  /// **'In OBS, open View > Stats.\nCheck Frames missed due to rendering lag.\nDuring rehearsal, decrease the number of active video sources one at a time.\nCheck the picture on the destination screen again.'**
  String get healthRenderSteps;

  /// No description provided for @healthDecoding.
  ///
  /// In en, this message translates to:
  /// **'Active video'**
  String get healthDecoding;

  /// No description provided for @healthDecodeCounts.
  ///
  /// In en, this message translates to:
  /// **'GPU × {fast}  ·  CPU × {cpu}'**
  String healthDecodeCounts(String fast, String cpu);

  /// No description provided for @healthDecodeNone.
  ///
  /// In en, this message translates to:
  /// **'No video playing'**
  String get healthDecodeNone;

  /// No description provided for @healthDecodeError.
  ///
  /// In en, this message translates to:
  /// **'Playback failures · {count}'**
  String healthDecodeError(String count);

  /// No description provided for @healthDevice.
  ///
  /// In en, this message translates to:
  /// **'Local audio'**
  String get healthDevice;

  /// No description provided for @healthDeviceActive.
  ///
  /// In en, this message translates to:
  /// **'Audio device active'**
  String get healthDeviceActive;

  /// No description provided for @healthDeviceOff.
  ///
  /// In en, this message translates to:
  /// **'Output off'**
  String get healthDeviceOff;

  /// No description provided for @healthDeviceOpening.
  ///
  /// In en, this message translates to:
  /// **'Connecting…'**
  String get healthDeviceOpening;

  /// No description provided for @healthDeviceMissing.
  ///
  /// In en, this message translates to:
  /// **'Audio device unavailable'**
  String get healthDeviceMissing;

  /// No description provided for @healthRestored.
  ///
  /// In en, this message translates to:
  /// **'The library is from the backup of {when}'**
  String healthRestored(String when);

  /// No description provided for @healthRestoredEffect.
  ///
  /// In en, this message translates to:
  /// **'The library file was damaged. Changes after that time are missing.'**
  String get healthRestoredEffect;

  /// No description provided for @healthRestoredSteps.
  ///
  /// In en, this message translates to:
  /// **'Check the rundown for this service.\nCheck the drive of the booth computer.'**
  String get healthRestoredSteps;

  /// No description provided for @healthNoBackup.
  ///
  /// In en, this message translates to:
  /// **'The library has no new backup'**
  String get healthNoBackup;

  /// No description provided for @healthNoBackupEffect.
  ///
  /// In en, this message translates to:
  /// **'myPresenter could not write to the backup folder at startup.'**
  String get healthNoBackupEffect;

  /// No description provided for @healthNoBackupSteps.
  ///
  /// In en, this message translates to:
  /// **'Connect the backup drive to the booth computer.\nIn Settings > Import and backups, check the backup folder.\nStart myPresenter again on the booth computer.'**
  String get healthNoBackupSteps;

  /// No description provided for @healthBackupFolder.
  ///
  /// In en, this message translates to:
  /// **'Backup folder settings'**
  String get healthBackupFolder;

  /// No description provided for @healthBackupFolderTip.
  ///
  /// In en, this message translates to:
  /// **'Backup folder settings. Shows the folder for saved backups. The files do not change.'**
  String get healthBackupFolderTip;

  /// No description provided for @healthBackupSync.
  ///
  /// In en, this message translates to:
  /// **'Cloud backup settings'**
  String get healthBackupSync;

  /// No description provided for @healthBackupSyncTip.
  ///
  /// In en, this message translates to:
  /// **'Cloud backup settings. Shows the cloud backup status and settings. The files do not change.'**
  String get healthBackupSyncTip;

  /// No description provided for @healthBackupBooth.
  ///
  /// In en, this message translates to:
  /// **'On the booth computer, open Settings > Import and backups.'**
  String get healthBackupBooth;

  /// No description provided for @healthFirewall.
  ///
  /// In en, this message translates to:
  /// **'Windows Firewall can block connections to myPresenter'**
  String get healthFirewall;

  /// No description provided for @healthFirewallEffect.
  ///
  /// In en, this message translates to:
  /// **'Receivers on other computers, such as vMix and OBS, may not connect. The speaker’s laptop connects through the internet instead of this network, with a little more delay.'**
  String get healthFirewallEffect;

  /// No description provided for @healthFirewallFix.
  ///
  /// In en, this message translates to:
  /// **'Add a Windows Firewall rule for private networks. Windows asks for administrator approval.'**
  String get healthFirewallFix;

  /// No description provided for @healthRenderer.
  ///
  /// In en, this message translates to:
  /// **'The CPU is rendering the screens'**
  String get healthRenderer;

  /// No description provided for @healthRendererEffect.
  ///
  /// In en, this message translates to:
  /// **'The computer can skip frames when you play a video.'**
  String get healthRendererEffect;

  /// No description provided for @healthRendererSteps.
  ///
  /// In en, this message translates to:
  /// **'Check the graphics driver on the booth computer.\nBefore the service, restart myPresenter with the dedicated GPU.'**
  String get healthRendererSteps;

  /// No description provided for @healthSlowFrames.
  ///
  /// In en, this message translates to:
  /// **'The computer needs more time per frame'**
  String get healthSlowFrames;

  /// No description provided for @healthSlowEffect.
  ///
  /// In en, this message translates to:
  /// **'99% of frames took up to {actual} ms against a target of {expected} ms. Video may stutter.'**
  String healthSlowEffect(String actual, String expected);

  /// No description provided for @healthSlowSteps.
  ///
  /// In en, this message translates to:
  /// **'Close unused apps on the booth computer.\nCheck again after 10 seconds.'**
  String get healthSlowSteps;

  /// No description provided for @healthDeviceEffect.
  ///
  /// In en, this message translates to:
  /// **'The selected device cannot play sound. Audio on network outputs is separate.'**
  String get healthDeviceEffect;

  /// No description provided for @healthDeviceSteps.
  ///
  /// In en, this message translates to:
  /// **'Check the audio cable and device.\nIn Settings, check the audio output.\nBefore the service, play a test sound.'**
  String get healthDeviceSteps;

  /// No description provided for @healthUnheard.
  ///
  /// In en, this message translates to:
  /// **'Sound plays, but no output device is selected'**
  String get healthUnheard;

  /// No description provided for @healthUnheardEffect.
  ///
  /// In en, this message translates to:
  /// **'People hear nothing from the booth computer.'**
  String get healthUnheardEffect;

  /// No description provided for @healthUnheardSteps.
  ///
  /// In en, this message translates to:
  /// **'On the booth computer, open Settings, then Audio.\nSelect an output device.\nPlay the test sound.'**
  String get healthUnheardSteps;

  /// No description provided for @audioSettings.
  ///
  /// In en, this message translates to:
  /// **'Audio settings'**
  String get audioSettings;

  /// No description provided for @audioSettingsTip.
  ///
  /// In en, this message translates to:
  /// **'Audio settings. Opens Settings on the Audio page. The screens and the sound do not change.'**
  String get audioSettingsTip;

  /// No description provided for @healthDecodeEffect.
  ///
  /// In en, this message translates to:
  /// **'The image can freeze or disappear.'**
  String get healthDecodeEffect;

  /// No description provided for @healthDecodeSteps.
  ///
  /// In en, this message translates to:
  /// **'Check the current video and its background.\nTry a local copy of the file.\nReplace the file if it still fails.'**
  String get healthDecodeSteps;

  /// No description provided for @healthRenderStalled.
  ///
  /// In en, this message translates to:
  /// **'No render data for 5 seconds'**
  String get healthRenderStalled;

  /// No description provided for @healthRenderStalledEffect.
  ///
  /// In en, this message translates to:
  /// **'The screens can freeze. The last measurements are out of date.'**
  String get healthRenderStalledEffect;

  /// No description provided for @healthRenderStalledSteps.
  ///
  /// In en, this message translates to:
  /// **'Look at the physical screens.\nCheck the booth computer.\nCheck again when the picture moves.'**
  String get healthRenderStalledSteps;

  /// No description provided for @healthNoReceiver.
  ///
  /// In en, this message translates to:
  /// **'Nobody receives {subject}. {expected} uses it.'**
  String healthNoReceiver(String subject, String expected);

  /// No description provided for @healthNoReceiverEffect.
  ///
  /// In en, this message translates to:
  /// **'{expected} shows nothing from myPresenter.'**
  String healthNoReceiverEffect(String expected);

  /// No description provided for @healthNoReceiverSteps.
  ///
  /// In en, this message translates to:
  /// **'In vMix or OBS, select the NDI source again.\nMake sure that both computers are on the same network.\nMake sure that the firewall on each computer allows NDI.'**
  String get healthNoReceiverSteps;

  /// No description provided for @healthAlpha.
  ///
  /// In en, this message translates to:
  /// **'On {subject}, lyrics without a background show on a black box.'**
  String healthAlpha(String subject);

  /// No description provided for @healthAlphaEffect.
  ///
  /// In en, this message translates to:
  /// **'Presets {expected} have no background, but {subject} does not send a transparent background.'**
  String healthAlphaEffect(String subject, String expected);

  /// No description provided for @healthAlphaFix.
  ///
  /// In en, this message translates to:
  /// **'Send a transparent background on {subject}'**
  String healthAlphaFix(String subject);

  /// No description provided for @healthLink.
  ///
  /// In en, this message translates to:
  /// **'The network of this computer is slow ({actual} Mbit/s).'**
  String healthLink(String actual);

  /// No description provided for @healthLinkEffect.
  ///
  /// In en, this message translates to:
  /// **'Pictures in vMix or OBS can stop or stutter.'**
  String get healthLinkEffect;

  /// No description provided for @healthLinkStepsMac.
  ///
  /// In en, this message translates to:
  /// **'Connect a Cat 6 cable to a gigabit switch port.\nOpen System Settings > Network > Ethernet.\nSelect Details, then Hardware.\nCheck the link speed.'**
  String get healthLinkStepsMac;

  /// No description provided for @healthLinkSteps.
  ///
  /// In en, this message translates to:
  /// **'Connect a Cat 6 cable to a gigabit switch port.\nIn Windows, open Settings > Network & internet > Ethernet.\nCheck the link speed.'**
  String get healthLinkSteps;

  /// No description provided for @healthObsDown.
  ///
  /// In en, this message translates to:
  /// **'myPresenter cannot reach OBS.'**
  String get healthObsDown;

  /// No description provided for @healthObsDownEffect.
  ///
  /// In en, this message translates to:
  /// **'OBS is not checked, so problems on the stream stay hidden. Reason: {actual}'**
  String healthObsDownEffect(String actual);

  /// No description provided for @healthObsDownSteps.
  ///
  /// In en, this message translates to:
  /// **'Start OBS on the streaming computer.\nOpen Tools > WebSocket Server Settings.\nSelect Enable WebSocket server.\nCheck the port.\nAsk the administrator to save the OBS password here if required.'**
  String get healthObsDownSteps;

  /// No description provided for @healthVmixDown.
  ///
  /// In en, this message translates to:
  /// **'myPresenter cannot reach vMix.'**
  String get healthVmixDown;

  /// No description provided for @healthVmixDownEffect.
  ///
  /// In en, this message translates to:
  /// **'vMix is not checked. Reason: {actual}'**
  String healthVmixDownEffect(String actual);

  /// No description provided for @healthVmixDownSteps.
  ///
  /// In en, this message translates to:
  /// **'Start vMix.\nIn vMix, open Settings, then Web Controller.\nTurn on Web Controller. Use port 8088.\nSelect OK.'**
  String get healthVmixDownSteps;

  /// No description provided for @restartToUpdate.
  ///
  /// In en, this message translates to:
  /// **'Restart to update'**
  String get restartToUpdate;

  /// No description provided for @updateReady.
  ///
  /// In en, this message translates to:
  /// **'myPresenter {version} is ready. All outputs stop during restart.'**
  String updateReady(String version);

  /// No description provided for @closeTitle.
  ///
  /// In en, this message translates to:
  /// **'Close myPresenter?'**
  String get closeTitle;

  /// No description provided for @closeBody.
  ///
  /// In en, this message translates to:
  /// **'The outputs stop: {screens}. vMix and other receivers show black.'**
  String closeBody(String screens);

  /// No description provided for @keepRunning.
  ///
  /// In en, this message translates to:
  /// **'Keep running'**
  String get keepRunning;

  /// No description provided for @closeAndStop.
  ///
  /// In en, this message translates to:
  /// **'Close and stop outputs'**
  String get closeAndStop;

  /// No description provided for @setCheckUpdates.
  ///
  /// In en, this message translates to:
  /// **'Check for updates'**
  String get setCheckUpdates;

  /// No description provided for @olderBooth.
  ///
  /// In en, this message translates to:
  /// **'Older booth'**
  String get olderBooth;

  /// No description provided for @olderBoothHint.
  ///
  /// In en, this message translates to:
  /// **'The Live timer and End Live need myPresenter 0.4.6 or later. On the booth computer, open Settings → Updates.'**
  String get olderBoothHint;

  /// No description provided for @closeLiveBody.
  ///
  /// In en, this message translates to:
  /// **'Closing myPresenter ends Live and stops all outputs. Your rundown progress stays saved.'**
  String get closeLiveBody;

  /// No description provided for @closeLiveNow.
  ///
  /// In en, this message translates to:
  /// **'End Live and close'**
  String get closeLiveNow;

  /// No description provided for @restartLiveBody.
  ///
  /// In en, this message translates to:
  /// **'Restarting ends Live and stops all outputs. Your rundown progress stays saved.'**
  String get restartLiveBody;

  /// No description provided for @updateDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading {percent}%'**
  String updateDownloading(int percent);

  /// No description provided for @updateVerifying.
  ///
  /// In en, this message translates to:
  /// **'Verifying update…'**
  String get updateVerifying;

  /// No description provided for @updateCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'Update check failed'**
  String get updateCheckFailed;

  /// No description provided for @setChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking for updates…'**
  String get setChecking;

  /// No description provided for @setUpToDate.
  ///
  /// In en, this message translates to:
  /// **'myPresenter is up to date'**
  String get setUpToDate;

  /// No description provided for @restartTitle.
  ///
  /// In en, this message translates to:
  /// **'Restart to update?'**
  String get restartTitle;

  /// No description provided for @updateChanged.
  ///
  /// In en, this message translates to:
  /// **'Restart canceled. Check Live.'**
  String get updateChanged;

  /// No description provided for @installingUpdate.
  ///
  /// In en, this message translates to:
  /// **'Installing update…'**
  String get installingUpdate;

  /// No description provided for @restartBody.
  ///
  /// In en, this message translates to:
  /// **'All outputs stop during restart. Select the next cue when myPresenter opens again.'**
  String get restartBody;

  /// No description provided for @restartNow.
  ///
  /// In en, this message translates to:
  /// **'Restart now'**
  String get restartNow;

  /// No description provided for @scrFrameRate.
  ///
  /// In en, this message translates to:
  /// **'Frame rate for all outputs'**
  String get scrFrameRate;

  /// No description provided for @scrFrameRateHint.
  ///
  /// In en, this message translates to:
  /// **'Match the video mixer. Videos in progress keep their timing.'**
  String get scrFrameRateHint;

  /// No description provided for @scrRenameNdi.
  ///
  /// In en, this message translates to:
  /// **'After renaming, select the new NDI source in vMix or OBS'**
  String get scrRenameNdi;

  /// No description provided for @scrNdiSource.
  ///
  /// In en, this message translates to:
  /// **'NDI source: {name}'**
  String scrNdiSource(String name);

  /// No description provided for @scrChangeNote.
  ///
  /// In en, this message translates to:
  /// **'Apply changes only to the outputs you edited'**
  String get scrChangeNote;

  /// No description provided for @setImport.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get setImport;

  /// No description provided for @setImportTitle.
  ///
  /// In en, this message translates to:
  /// **'Replace the library with {n, plural, =1{1 presentation} other{{n} presentations}} from ProPresenter?'**
  String setImportTitle(int n);

  /// No description provided for @setRestoreTitle.
  ///
  /// In en, this message translates to:
  /// **'Replace the library with the backup from {date}?'**
  String setRestoreTitle(String date);

  /// No description provided for @setImportBody.
  ///
  /// In en, this message translates to:
  /// **'myPresenter saves a backup of the current library first. The current slide stays on air.'**
  String get setImportBody;

  /// No description provided for @setImporting.
  ///
  /// In en, this message translates to:
  /// **'Importing from ProPresenter. A large library takes about a minute.'**
  String get setImporting;

  /// No description provided for @setImported.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 presentation imported.} other{{n} presentations imported.}} The library before it is saved as a backup.'**
  String setImported(int n);

  /// No description provided for @setBackupList.
  ///
  /// In en, this message translates to:
  /// **'Saved backups'**
  String get setBackupList;

  /// No description provided for @setBackupNone.
  ///
  /// In en, this message translates to:
  /// **'No backups in this folder yet'**
  String get setBackupNone;

  /// No description provided for @setRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore library'**
  String get setRestore;

  /// No description provided for @setLibraryUnconfirmed.
  ///
  /// In en, this message translates to:
  /// **'The booth did not confirm the change. Check the library before you try again.'**
  String get setLibraryUnconfirmed;

  /// No description provided for @setRestored.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{Restored: 1 presentation.} other{Restored: {n} presentations.}} The library before it is saved as a backup.'**
  String setRestored(int n);

  /// No description provided for @edArchived.
  ///
  /// In en, this message translates to:
  /// **'Archived ({n})'**
  String edArchived(int n);

  /// No description provided for @edLook.
  ///
  /// In en, this message translates to:
  /// **'Preset'**
  String get edLook;

  /// No description provided for @edStageLayout.
  ///
  /// In en, this message translates to:
  /// **'Stage layout'**
  String get edStageLayout;

  /// No description provided for @edUnlocked.
  ///
  /// In en, this message translates to:
  /// **'Unlocked. Select Apply to update the screens.'**
  String get edUnlocked;

  /// No description provided for @edLockAgain.
  ///
  /// In en, this message translates to:
  /// **'Lock again'**
  String get edLockAgain;

  /// No description provided for @edNoPending.
  ///
  /// In en, this message translates to:
  /// **'No changes waiting'**
  String get edNoPending;

  /// No description provided for @edAppliedOnAir.
  ///
  /// In en, this message translates to:
  /// **'{names} applied. The screens show it now.'**
  String edAppliedOnAir(String names);

  /// No description provided for @edAppliedLater.
  ///
  /// In en, this message translates to:
  /// **'{names} applied. It shows the next time a slide uses it.'**
  String edAppliedLater(String names);

  /// No description provided for @edApplyUndone.
  ///
  /// In en, this message translates to:
  /// **'Restored {names}'**
  String edApplyUndone(String names);

  /// No description provided for @edEditUndone.
  ///
  /// In en, this message translates to:
  /// **'Change undone'**
  String get edEditUndone;

  /// No description provided for @edDiscarded.
  ///
  /// In en, this message translates to:
  /// **'Changes discarded'**
  String get edDiscarded;

  /// No description provided for @edWaits.
  ///
  /// In en, this message translates to:
  /// **'Select Apply to update outputs'**
  String get edWaits;

  /// No description provided for @edUsedBy.
  ///
  /// In en, this message translates to:
  /// **'Used by {n, plural, =1{1 slide} other{{n} slides}} in {p, plural, =1{1 presentation} other{{p} presentations}}'**
  String edUsedBy(int n, int p);

  /// No description provided for @edOwn.
  ///
  /// In en, this message translates to:
  /// **'“{name}” was selected directly on {n, plural, =1{1 slide} other{{n} slides}}.'**
  String edOwn(int n, String name);

  /// No description provided for @edAuto.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 slide uses} other{{n} slides use}} the default preset for {kind}.'**
  String edAuto(int n, String kind);

  /// No description provided for @edArchivedNote.
  ///
  /// In en, this message translates to:
  /// **'No slides in the library use this preset.'**
  String get edArchivedNote;

  /// No description provided for @edOnAirApply.
  ///
  /// In en, this message translates to:
  /// **'Apply updates live screens immediately. Undo restores the previous settings.'**
  String get edOnAirApply;

  /// No description provided for @edNotOnAir.
  ///
  /// In en, this message translates to:
  /// **'After Apply, changes appear the next time a slide uses {name}.'**
  String edNotOnAir(String name);

  /// No description provided for @edAudience.
  ///
  /// In en, this message translates to:
  /// **'Audience'**
  String get edAudience;

  /// No description provided for @edKeyedOver.
  ///
  /// In en, this message translates to:
  /// **'{top} keyed over {below}'**
  String edKeyedOver(String top, String below);

  /// No description provided for @edOver.
  ///
  /// In en, this message translates to:
  /// **'{top} over {below}'**
  String edOver(String top, String below);

  /// No description provided for @edLowerThird.
  ///
  /// In en, this message translates to:
  /// **'Lower third'**
  String get edLowerThird;

  /// No description provided for @edLowerThirdSub.
  ///
  /// In en, this message translates to:
  /// **'Keyed over the camera'**
  String get edLowerThirdSub;

  /// No description provided for @edStageGroup.
  ///
  /// In en, this message translates to:
  /// **'Stage'**
  String get edStageGroup;

  /// No description provided for @edKeyed.
  ///
  /// In en, this message translates to:
  /// **'keyed'**
  String get edKeyed;

  /// No description provided for @edText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get edText;

  /// No description provided for @edAsDesigned.
  ///
  /// In en, this message translates to:
  /// **'Use slide style'**
  String get edAsDesigned;

  /// No description provided for @edOneStyle.
  ///
  /// In en, this message translates to:
  /// **'Use preset style'**
  String get edOneStyle;

  /// No description provided for @edStylesToday.
  ///
  /// In en, this message translates to:
  /// **'{n} slides in the library use {s} text styles in {p, plural, =1{1 position} other{{p} positions}}'**
  String edStylesToday(int n, int s, int p);

  /// No description provided for @edRestyled.
  ///
  /// In en, this message translates to:
  /// **'Styled by preset'**
  String get edRestyled;

  /// No description provided for @edNoSlides.
  ///
  /// In en, this message translates to:
  /// **'No slides on this screen'**
  String get edNoSlides;

  /// No description provided for @edStagePair.
  ///
  /// In en, this message translates to:
  /// **'Stage layout {name} for {kind}'**
  String edStagePair(String name, String kind);

  /// No description provided for @edStageNone.
  ///
  /// In en, this message translates to:
  /// **'The Stage layout follows the slide type'**
  String get edStageNone;

  /// No description provided for @edEditStage.
  ///
  /// In en, this message translates to:
  /// **'Edit Stage layout'**
  String get edEditStage;

  /// No description provided for @edKeepsOwn.
  ///
  /// In en, this message translates to:
  /// **'Stage layout · {name}'**
  String edKeepsOwn(String name);

  /// No description provided for @edPreview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get edPreview;

  /// No description provided for @edPreviewOnly.
  ///
  /// In en, this message translates to:
  /// **'Select Apply to update the screens'**
  String get edPreviewOnly;

  /// No description provided for @edNow.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get edNow;

  /// No description provided for @edWithChanges.
  ///
  /// In en, this message translates to:
  /// **'Draft'**
  String get edWithChanges;

  /// No description provided for @edSafe.
  ///
  /// In en, this message translates to:
  /// **'Safe area'**
  String get edSafe;

  /// No description provided for @edMask.
  ///
  /// In en, this message translates to:
  /// **'LED mask'**
  String get edMask;

  /// No description provided for @edOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get edOff;

  /// No description provided for @edSample.
  ///
  /// In en, this message translates to:
  /// **'Sample'**
  String get edSample;

  /// No description provided for @edTypical.
  ///
  /// In en, this message translates to:
  /// **'From library'**
  String get edTypical;

  /// No description provided for @edLongest.
  ///
  /// In en, this message translates to:
  /// **'Longest line'**
  String get edLongest;

  /// No description provided for @edMost.
  ///
  /// In en, this message translates to:
  /// **'Most lines'**
  String get edMost;

  /// No description provided for @edSlideOf.
  ///
  /// In en, this message translates to:
  /// **'slide {i} of {n}'**
  String edSlideOf(int i, int n);

  /// No description provided for @edChars.
  ///
  /// In en, this message translates to:
  /// **'{n} characters in one line'**
  String edChars(int n);

  /// No description provided for @edLinesN.
  ///
  /// In en, this message translates to:
  /// **'{n} lines'**
  String edLinesN(int n);

  /// No description provided for @edPrevSample.
  ///
  /// In en, this message translates to:
  /// **'Previous sample'**
  String get edPrevSample;

  /// No description provided for @edNextSample.
  ///
  /// In en, this message translates to:
  /// **'Next sample'**
  String get edNextSample;

  /// No description provided for @edStyleOn.
  ///
  /// In en, this message translates to:
  /// **'Style on {screen}'**
  String edStyleOn(String screen);

  /// No description provided for @edElText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get edElText;

  /// No description provided for @edElRef.
  ///
  /// In en, this message translates to:
  /// **'Reference'**
  String get edElRef;

  /// No description provided for @edElVerse.
  ///
  /// In en, this message translates to:
  /// **'Verse'**
  String get edElVerse;

  /// No description provided for @edElBand.
  ///
  /// In en, this message translates to:
  /// **'Band picture'**
  String get edElBand;

  /// No description provided for @edFont.
  ///
  /// In en, this message translates to:
  /// **'Font'**
  String get edFont;

  /// No description provided for @edEnterNumber.
  ///
  /// In en, this message translates to:
  /// **'Enter a number'**
  String get edEnterNumber;

  /// No description provided for @edSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get edSize;

  /// No description provided for @edCaps.
  ///
  /// In en, this message translates to:
  /// **'Capitals'**
  String get edCaps;

  /// No description provided for @edColour.
  ///
  /// In en, this message translates to:
  /// **'Color'**
  String get edColour;

  /// No description provided for @edOutline.
  ///
  /// In en, this message translates to:
  /// **'Outline'**
  String get edOutline;

  /// No description provided for @edBand.
  ///
  /// In en, this message translates to:
  /// **'Band'**
  String get edBand;

  /// No description provided for @edBandNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get edBandNone;

  /// No description provided for @edBandSoft.
  ///
  /// In en, this message translates to:
  /// **'Soft'**
  String get edBandSoft;

  /// No description provided for @edBandSolid.
  ///
  /// In en, this message translates to:
  /// **'Solid'**
  String get edBandSolid;

  /// No description provided for @edOpacity.
  ///
  /// In en, this message translates to:
  /// **'Opacity'**
  String get edOpacity;

  /// No description provided for @edPosition.
  ///
  /// In en, this message translates to:
  /// **'Position'**
  String get edPosition;

  /// No description provided for @edLyricPosition.
  ///
  /// In en, this message translates to:
  /// **'Lyric position'**
  String get edLyricPosition;

  /// No description provided for @edUsePresetStyle.
  ///
  /// In en, this message translates to:
  /// **'Use preset text style'**
  String get edUsePresetStyle;

  /// No description provided for @edLyricsHidden.
  ///
  /// In en, this message translates to:
  /// **'Lyrics are hidden on this screen'**
  String get edLyricsHidden;

  /// No description provided for @edCustomPosition.
  ///
  /// In en, this message translates to:
  /// **'Custom position'**
  String get edCustomPosition;

  /// No description provided for @edDragLyrics.
  ///
  /// In en, this message translates to:
  /// **'Drag the text box in the preview'**
  String get edDragLyrics;

  /// No description provided for @edPLower.
  ///
  /// In en, this message translates to:
  /// **'Lower third'**
  String get edPLower;

  /// No description provided for @edPCentre.
  ///
  /// In en, this message translates to:
  /// **'Center'**
  String get edPCentre;

  /// No description provided for @edPTop.
  ///
  /// In en, this message translates to:
  /// **'Top'**
  String get edPTop;

  /// No description provided for @edLinesFit.
  ///
  /// In en, this message translates to:
  /// **'{n} lines fit'**
  String edLinesFit(int n);

  /// No description provided for @edReplace.
  ///
  /// In en, this message translates to:
  /// **'Replace…'**
  String get edReplace;

  /// No description provided for @edRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get edRemove;

  /// No description provided for @edFile.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get edFile;

  /// No description provided for @edCut.
  ///
  /// In en, this message translates to:
  /// **'Text exceeds this box on {n} of {total} {look} slides.'**
  String edCut(int n, int total, String look);

  /// No description provided for @edWraps.
  ///
  /// In en, this message translates to:
  /// **'Text wraps on {n} more slides.'**
  String edWraps(int n);

  /// No description provided for @edAllFit.
  ///
  /// In en, this message translates to:
  /// **'Every {look} slide fits'**
  String edAllFit(String look);

  /// No description provided for @edFitNote.
  ///
  /// In en, this message translates to:
  /// **'Measured with the fonts on this computer'**
  String get edFitNote;

  /// No description provided for @edNotInstalled.
  ///
  /// In en, this message translates to:
  /// **'Font unavailable. Another font replaces it.'**
  String get edNotInstalled;

  /// No description provided for @edMissingTag.
  ///
  /// In en, this message translates to:
  /// **'{font} (missing)'**
  String edMissingTag(String font);

  /// No description provided for @edStageUse.
  ///
  /// In en, this message translates to:
  /// **'Automatic Stage layout for {kind} ({n} slides)'**
  String edStageUse(String kind, int n);

  /// No description provided for @edStageUnsent.
  ///
  /// In en, this message translates to:
  /// **'{screen} has no destination.'**
  String edStageUnsent(String screen);

  /// No description provided for @edStageNoUse.
  ///
  /// In en, this message translates to:
  /// **'No Stage output uses this layout automatically'**
  String get edStageNoUse;

  /// No description provided for @edOnStageApply.
  ///
  /// In en, this message translates to:
  /// **'Apply updates Stage immediately. Undo restores the previous layout.'**
  String get edOnStageApply;

  /// No description provided for @edStageNotOn.
  ///
  /// In en, this message translates to:
  /// **'After Apply, Stage shows the changes the next time it uses this layout.'**
  String get edStageNotOn;

  /// No description provided for @edStageSaved.
  ///
  /// In en, this message translates to:
  /// **'{names} saved. Stage shows the changes the next time it uses this layout.'**
  String edStageSaved(String names);

  /// No description provided for @edSeenOn.
  ///
  /// In en, this message translates to:
  /// **'Seen on'**
  String get edSeenOn;

  /// No description provided for @edSeenScreen.
  ///
  /// In en, this message translates to:
  /// **'{name} · {w} × {h}'**
  String edSeenScreen(String name, int w, int h);

  /// No description provided for @edSeenLayout.
  ///
  /// In en, this message translates to:
  /// **'Layout · {w} × {h}'**
  String edSeenLayout(int w, int h);

  /// No description provided for @edStretch.
  ///
  /// In en, this message translates to:
  /// **'On {name}, boxes scale to {x}% width and {y}% height. Text scales to {t}%.'**
  String edStretch(String name, int x, int y, int t);

  /// No description provided for @edAsShown.
  ///
  /// In en, this message translates to:
  /// **'Placed as {name} shows it: {w} × {h}'**
  String edAsShown(String name, int w, int h);

  /// No description provided for @edDeleted.
  ///
  /// In en, this message translates to:
  /// **'{name} deleted'**
  String edDeleted(String name);

  /// No description provided for @edAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get edAdd;

  /// No description provided for @edACur.
  ///
  /// In en, this message translates to:
  /// **'Current slide text'**
  String get edACur;

  /// No description provided for @edANext.
  ///
  /// In en, this message translates to:
  /// **'Next slide text'**
  String get edANext;

  /// No description provided for @edACurPic.
  ///
  /// In en, this message translates to:
  /// **'Current slide picture'**
  String get edACurPic;

  /// No description provided for @edANextPic.
  ///
  /// In en, this message translates to:
  /// **'Next slide picture'**
  String get edANextPic;

  /// No description provided for @edATimer.
  ///
  /// In en, this message translates to:
  /// **'Timer: {name}'**
  String edATimer(String name);

  /// No description provided for @edAClock.
  ///
  /// In en, this message translates to:
  /// **'Clock'**
  String get edAClock;

  /// No description provided for @edAMsg.
  ///
  /// In en, this message translates to:
  /// **'Stage message'**
  String get edAMsg;

  /// No description provided for @edAOut.
  ///
  /// In en, this message translates to:
  /// **'Output: {name}'**
  String edAOut(String name);

  /// No description provided for @edALabel.
  ///
  /// In en, this message translates to:
  /// **'Label'**
  String get edALabel;

  /// No description provided for @edALabelText.
  ///
  /// In en, this message translates to:
  /// **'Label: {text}'**
  String edALabelText(String text);

  /// No description provided for @edAOther.
  ///
  /// In en, this message translates to:
  /// **'Not shown: {name}'**
  String edAOther(String name);

  /// No description provided for @edAlL.
  ///
  /// In en, this message translates to:
  /// **'Align left'**
  String get edAlL;

  /// No description provided for @edAlC.
  ///
  /// In en, this message translates to:
  /// **'Center horizontally'**
  String get edAlC;

  /// No description provided for @edAlR.
  ///
  /// In en, this message translates to:
  /// **'Align right'**
  String get edAlR;

  /// No description provided for @edAlT.
  ///
  /// In en, this message translates to:
  /// **'Align top'**
  String get edAlT;

  /// No description provided for @edAlM.
  ///
  /// In en, this message translates to:
  /// **'Center vertically'**
  String get edAlM;

  /// No description provided for @edAlB.
  ///
  /// In en, this message translates to:
  /// **'Align bottom'**
  String get edAlB;

  /// No description provided for @alignElement.
  ///
  /// In en, this message translates to:
  /// **'Align element'**
  String get alignElement;

  /// No description provided for @alignElementMenuTip.
  ///
  /// In en, this message translates to:
  /// **'Align element. Lists positions in the safe area of the slide. Press Esc to close without moving the element.'**
  String get alignElementMenuTip;

  /// No description provided for @alignStageElementMenuTip.
  ///
  /// In en, this message translates to:
  /// **'Align element. Lists positions on the full Stage screen. Press Esc to close without moving the element.'**
  String get alignStageElementMenuTip;

  /// No description provided for @alignElementTip.
  ///
  /// In en, this message translates to:
  /// **'{name}. Moves the selected element to this position. Ctrl+Z restores its previous position.'**
  String alignElementTip(String name);

  /// No description provided for @edFwd.
  ///
  /// In en, this message translates to:
  /// **'Bring forward'**
  String get edFwd;

  /// No description provided for @edBack.
  ///
  /// In en, this message translates to:
  /// **'Send backward'**
  String get edBack;

  /// No description provided for @edDel.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get edDel;

  /// No description provided for @edElements.
  ///
  /// In en, this message translates to:
  /// **'Elements'**
  String get edElements;

  /// No description provided for @edFrontFirst.
  ///
  /// In en, this message translates to:
  /// **'Front first'**
  String get edFrontFirst;

  /// No description provided for @edShows.
  ///
  /// In en, this message translates to:
  /// **'Shows'**
  String get edShows;

  /// No description provided for @edFit.
  ///
  /// In en, this message translates to:
  /// **'Fit'**
  String get edFit;

  /// No description provided for @edFitGrow.
  ///
  /// In en, this message translates to:
  /// **'Shrink and grow to fit'**
  String get edFitGrow;

  /// No description provided for @edFitShrink.
  ///
  /// In en, this message translates to:
  /// **'Shrink to fit'**
  String get edFitShrink;

  /// No description provided for @edFitFixed.
  ///
  /// In en, this message translates to:
  /// **'Fixed size'**
  String get edFitFixed;

  /// No description provided for @edOnProjector.
  ///
  /// In en, this message translates to:
  /// **'On the {name}: {n} px'**
  String edOnProjector(String name, int n);

  /// No description provided for @edSampleMsg.
  ///
  /// In en, this message translates to:
  /// **'Sample message'**
  String get edSampleMsg;

  /// No description provided for @edFallback.
  ///
  /// In en, this message translates to:
  /// **'The imported output is unavailable. Showing {name}.'**
  String edFallback(String name);

  /// No description provided for @edLabelText.
  ///
  /// In en, this message translates to:
  /// **'Label text'**
  String get edLabelText;

  /// No description provided for @edAlign.
  ///
  /// In en, this message translates to:
  /// **'Alignment'**
  String get edAlign;

  /// No description provided for @edValign.
  ///
  /// In en, this message translates to:
  /// **'Vertical'**
  String get edValign;

  /// No description provided for @edSavedAsYouGo.
  ///
  /// In en, this message translates to:
  /// **'Slide edits save automatically for all cards that use this content'**
  String get edSavedAsYouGo;

  /// No description provided for @edSlideN.
  ///
  /// In en, this message translates to:
  /// **'Slide {i} of {n}'**
  String edSlideN(int i, int n);

  /// No description provided for @edAddText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get edAddText;

  /// No description provided for @edAddPic.
  ///
  /// In en, this message translates to:
  /// **'Picture'**
  String get edAddPic;

  /// No description provided for @edNewText.
  ///
  /// In en, this message translates to:
  /// **'New text'**
  String get edNewText;

  /// No description provided for @edOnAirSlide.
  ///
  /// In en, this message translates to:
  /// **'Screens update after each word or drop, or 1 second after the last arrow key.'**
  String get edOnAirSlide;

  /// No description provided for @edChosenHere.
  ///
  /// In en, this message translates to:
  /// **'{name}, chosen on this slide'**
  String edChosenHere(String name);

  /// No description provided for @edUseAuto.
  ///
  /// In en, this message translates to:
  /// **'Use default preset “{name}”'**
  String edUseAuto(String name);

  /// No description provided for @edAutoNow.
  ///
  /// In en, this message translates to:
  /// **'Automatic · {name}'**
  String edAutoNow(String name);

  /// No description provided for @edOnScreens.
  ///
  /// In en, this message translates to:
  /// **'Preview of the “{name}” preset'**
  String edOnScreens(String name);

  /// No description provided for @edThemedOn.
  ///
  /// In en, this message translates to:
  /// **'Edit {name} to change this text style on {screen} for all matching slides'**
  String edThemedOn(String screen, String name);

  /// No description provided for @edSameBox.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{The other slide in {p} has the same text box.} other{{n} other slides in {p} have the same text box.}}'**
  String edSameBox(int n, String p);

  /// No description provided for @edSameChange.
  ///
  /// In en, this message translates to:
  /// **'Apply to matching slides'**
  String get edSameChange;

  /// No description provided for @edSameDone.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{Changed on 1 more slide} other{Changed on {n} more slides}}'**
  String edSameDone(int n);

  /// No description provided for @edSafeWarn.
  ///
  /// In en, this message translates to:
  /// **'Text extends {px} px beyond the safe area. Some screens may cut it off.'**
  String edSafeWarn(int px);

  /// No description provided for @edMaskWarn.
  ///
  /// In en, this message translates to:
  /// **'Part of this text sits where {mask} darkens the LED wall.'**
  String edMaskWarn(String mask);

  /// No description provided for @edTextBox.
  ///
  /// In en, this message translates to:
  /// **'Text box'**
  String get edTextBox;

  /// No description provided for @edPicture.
  ///
  /// In en, this message translates to:
  /// **'Picture'**
  String get edPicture;

  /// No description provided for @edEnterEdit.
  ///
  /// In en, this message translates to:
  /// **'Enter edits the text, Esc stops'**
  String get edEnterEdit;

  /// No description provided for @edKeysCanvas.
  ///
  /// In en, this message translates to:
  /// **'Arrows move the selected box, Shift for 10 px, Ctrl to resize. Alt while dragging: no snapping. F1–F6 still clear the screens.'**
  String get edKeysCanvas;

  /// No description provided for @edTyping.
  ///
  /// In en, this message translates to:
  /// **'Typing in the text box. Esc gives the keys back to the canvas.'**
  String get edTyping;

  /// No description provided for @edNothingSel.
  ///
  /// In en, this message translates to:
  /// **'Select an element on the canvas or in the list'**
  String get edNothingSel;

  /// No description provided for @edCanvasLabel.
  ///
  /// In en, this message translates to:
  /// **'Canvas, {w} by {h}. Press Tab to select the next element. Use arrow keys to move it.'**
  String edCanvasLabel(int w, int h);

  /// No description provided for @edNoPicture.
  ///
  /// In en, this message translates to:
  /// **'Picture file not found'**
  String get edNoPicture;

  /// No description provided for @edChoosePicture.
  ///
  /// In en, this message translates to:
  /// **'Picture file path'**
  String get edChoosePicture;

  /// No description provided for @edLeft.
  ///
  /// In en, this message translates to:
  /// **'Left'**
  String get edLeft;

  /// No description provided for @edCentre.
  ///
  /// In en, this message translates to:
  /// **'Center'**
  String get edCentre;

  /// No description provided for @edRight.
  ///
  /// In en, this message translates to:
  /// **'Right'**
  String get edRight;

  /// No description provided for @edTop.
  ///
  /// In en, this message translates to:
  /// **'Top'**
  String get edTop;

  /// No description provided for @edMiddle.
  ///
  /// In en, this message translates to:
  /// **'Middle'**
  String get edMiddle;

  /// No description provided for @edBottom.
  ///
  /// In en, this message translates to:
  /// **'Bottom'**
  String get edBottom;

  /// No description provided for @modeLive.
  ///
  /// In en, this message translates to:
  /// **'Live'**
  String get modeLive;

  /// No description provided for @modeEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get modeEdit;

  /// No description provided for @modeTabs.
  ///
  /// In en, this message translates to:
  /// **'Live or Edit'**
  String get modeTabs;

  /// No description provided for @modeLiveTip.
  ///
  /// In en, this message translates to:
  /// **'Show cards on the screens or clear them'**
  String get modeLiveTip;

  /// No description provided for @modeEditTip.
  ///
  /// In en, this message translates to:
  /// **'Edit the rundown, lyrics, media and screens'**
  String get modeEditTip;

  /// No description provided for @searchTip.
  ///
  /// In en, this message translates to:
  /// **'Find content, menus and actions'**
  String get searchTip;

  /// No description provided for @keysTypeShort.
  ///
  /// In en, this message translates to:
  /// **'Typing\nEsc to exit'**
  String get keysTypeShort;

  /// No description provided for @editSavedLine.
  ///
  /// In en, this message translates to:
  /// **'Saved. Changes appear in Live.'**
  String get editSavedLine;

  /// No description provided for @rundown.
  ///
  /// In en, this message translates to:
  /// **'Rundown'**
  String get rundown;

  /// No description provided for @noRundown.
  ///
  /// In en, this message translates to:
  /// **'No rundown yet'**
  String get noRundown;

  /// No description provided for @rundownPickTip.
  ///
  /// In en, this message translates to:
  /// **'Select a rundown without going live'**
  String get rundownPickTip;

  /// No description provided for @serviceMap.
  ///
  /// In en, this message translates to:
  /// **'Service map'**
  String get serviceMap;

  /// No description provided for @segmentOnAir.
  ///
  /// In en, this message translates to:
  /// **'Current segment'**
  String get segmentOnAir;

  /// No description provided for @segmentLastKnown.
  ///
  /// In en, this message translates to:
  /// **'Last confirmed segment'**
  String get segmentLastKnown;

  /// No description provided for @segmentNext.
  ///
  /// In en, this message translates to:
  /// **'Next segment: {name}'**
  String segmentNext(String name);

  /// No description provided for @segmentUntitled.
  ///
  /// In en, this message translates to:
  /// **'Cards'**
  String get segmentUntitled;

  /// No description provided for @segmentTip.
  ///
  /// In en, this message translates to:
  /// **'View {name} in the rundown without going live'**
  String segmentTip(String name);

  /// No description provided for @segmentDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get segmentDone;

  /// No description provided for @segmentNow.
  ///
  /// In en, this message translates to:
  /// **'now'**
  String get segmentNow;

  /// No description provided for @segmentAhead.
  ///
  /// In en, this message translates to:
  /// **'still to come'**
  String get segmentAhead;

  /// No description provided for @itemDone.
  ///
  /// In en, this message translates to:
  /// **'done'**
  String get itemDone;

  /// No description provided for @stripLeft.
  ///
  /// In en, this message translates to:
  /// **'{value} min left'**
  String stripLeft(String value);

  /// No description provided for @stripOver.
  ///
  /// In en, this message translates to:
  /// **'{value} min over'**
  String stripOver(String value);

  /// No description provided for @stripStart.
  ///
  /// In en, this message translates to:
  /// **'Starts at about {time}'**
  String stripStart(String time);

  /// No description provided for @stripSpent.
  ///
  /// In en, this message translates to:
  /// **'Took {value} min'**
  String stripSpent(String value);

  /// No description provided for @runSheet.
  ///
  /// In en, this message translates to:
  /// **'Service timing'**
  String get runSheet;

  /// No description provided for @runSchedule.
  ///
  /// In en, this message translates to:
  /// **'Plan card durations'**
  String get runSchedule;

  /// No description provided for @runCardTimes.
  ///
  /// In en, this message translates to:
  /// **'Planned card durations'**
  String get runCardTimes;

  /// No description provided for @runTimingTip.
  ///
  /// In en, this message translates to:
  /// **'Enter minutes or mm:ss. These times only affect the finish estimate in Live.'**
  String get runTimingTip;

  /// No description provided for @runDurationError.
  ///
  /// In en, this message translates to:
  /// **'Enter 0 to 1440 minutes, or a time such as 2:30.'**
  String get runDurationError;

  /// No description provided for @runElapsed.
  ///
  /// In en, this message translates to:
  /// **'{value} elapsed'**
  String runElapsed(String value);

  /// No description provided for @runBudget.
  ///
  /// In en, this message translates to:
  /// **'{elapsed} of {planned}'**
  String runBudget(String elapsed, String planned);

  /// No description provided for @runPlanned.
  ///
  /// In en, this message translates to:
  /// **'Planned · {time}'**
  String runPlanned(String time);

  /// No description provided for @runFinishShort.
  ///
  /// In en, this message translates to:
  /// **'Est. finish {time}'**
  String runFinishShort(String time);

  /// No description provided for @runFinish.
  ///
  /// In en, this message translates to:
  /// **'Est. finish {time}'**
  String runFinish(String time);

  /// No description provided for @runDeadline.
  ///
  /// In en, this message translates to:
  /// **'Target {time}'**
  String runDeadline(String time);

  /// No description provided for @runLate.
  ///
  /// In en, this message translates to:
  /// **'{value} late'**
  String runLate(String value);

  /// No description provided for @runEarly.
  ///
  /// In en, this message translates to:
  /// **'{value} early'**
  String runEarly(String value);

  /// No description provided for @runOnTime.
  ///
  /// In en, this message translates to:
  /// **'On time'**
  String get runOnTime;

  /// No description provided for @runAfter.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =0{Last segment} =1{1 segment left} other{{n} segments left}}'**
  String runAfter(int n);

  /// No description provided for @runMissing.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 card needs a duration for the estimate.} other{{n} cards need a duration for the estimate.}}'**
  String runMissing(int n);

  /// No description provided for @runMissingShort.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 missing} other{{n} missing}}'**
  String runMissingShort(int n);

  /// No description provided for @runEstimateOnly.
  ///
  /// In en, this message translates to:
  /// **'Only the estimate for this card changes. Playback and timers stay the same.'**
  String get runEstimateOnly;

  /// No description provided for @runExtend.
  ///
  /// In en, this message translates to:
  /// **'Add 15 min'**
  String get runExtend;

  /// No description provided for @runUntil.
  ///
  /// In en, this message translates to:
  /// **'Time left (minutes)'**
  String get runUntil;

  /// No description provided for @runApply.
  ///
  /// In en, this message translates to:
  /// **'Set time left'**
  String get runApply;

  /// No description provided for @runUpdate.
  ///
  /// In en, this message translates to:
  /// **'Update estimate'**
  String get runUpdate;

  /// No description provided for @runReset.
  ///
  /// In en, this message translates to:
  /// **'Use planned duration'**
  String get runReset;

  /// No description provided for @runClear.
  ///
  /// In en, this message translates to:
  /// **'Remove estimate'**
  String get runClear;

  /// No description provided for @runChanged.
  ///
  /// In en, this message translates to:
  /// **'The live card changed. Check the timing again.'**
  String get runChanged;

  /// No description provided for @runOmit.
  ///
  /// In en, this message translates to:
  /// **'Skip this segment'**
  String get runOmit;

  /// No description provided for @runOmitCard.
  ///
  /// In en, this message translates to:
  /// **'Skip this card'**
  String get runOmitCard;

  /// No description provided for @runOmitVideo.
  ///
  /// In en, this message translates to:
  /// **'Skip this video'**
  String get runOmitVideo;

  /// No description provided for @runRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore segment'**
  String get runRestore;

  /// No description provided for @runRestoreCard.
  ///
  /// In en, this message translates to:
  /// **'Restore card'**
  String get runRestoreCard;

  /// No description provided for @runOmitted.
  ///
  /// In en, this message translates to:
  /// **'Skipped'**
  String get runOmitted;

  /// No description provided for @runScope.
  ///
  /// In en, this message translates to:
  /// **'For this service only'**
  String get runScope;

  /// No description provided for @runGoNext.
  ///
  /// In en, this message translates to:
  /// **'End this segment…'**
  String get runGoNext;

  /// No description provided for @runGoCard.
  ///
  /// In en, this message translates to:
  /// **'Skip playing video…'**
  String get runGoCard;

  /// No description provided for @runTake.
  ///
  /// In en, this message translates to:
  /// **'Show {name} now'**
  String runTake(String name);

  /// No description provided for @runReviewTake.
  ///
  /// In en, this message translates to:
  /// **'Cue this card first. Press Space when you’re ready to show it.'**
  String get runReviewTake;

  /// No description provided for @runAfterTake.
  ///
  /// In en, this message translates to:
  /// **'This card will immediately replace the one on air'**
  String get runAfterTake;

  /// No description provided for @runReview.
  ///
  /// In en, this message translates to:
  /// **'Next segments'**
  String get runReview;

  /// No description provided for @runPrepare.
  ///
  /// In en, this message translates to:
  /// **'Cue for Space'**
  String get runPrepare;

  /// No description provided for @runReturn.
  ///
  /// In en, this message translates to:
  /// **'Back to service timing'**
  String get runReturn;

  /// No description provided for @runSaveDurations.
  ///
  /// In en, this message translates to:
  /// **'Save durations'**
  String get runSaveDurations;

  /// No description provided for @runNextDay.
  ///
  /// In en, this message translates to:
  /// **'{time} (+1 day)'**
  String runNextDay(String time);

  /// No description provided for @orderAfterLive.
  ///
  /// In en, this message translates to:
  /// **'After live section'**
  String get orderAfterLive;

  /// No description provided for @orderAtEnd.
  ///
  /// In en, this message translates to:
  /// **'End of song'**
  String get orderAtEnd;

  /// No description provided for @orderAddTwo.
  ///
  /// In en, this message translates to:
  /// **'Repeat twice more'**
  String get orderAddTwo;

  /// No description provided for @orderInsertNext.
  ///
  /// In en, this message translates to:
  /// **'Add after the live section'**
  String get orderInsertNext;

  /// No description provided for @serviceToday.
  ///
  /// In en, this message translates to:
  /// **'Service {n} today'**
  String serviceToday(int n);

  /// No description provided for @startOver.
  ///
  /// In en, this message translates to:
  /// **'Start again'**
  String get startOver;

  /// No description provided for @startOverShort.
  ///
  /// In en, this message translates to:
  /// **'Start again'**
  String get startOverShort;

  /// No description provided for @startOverTip.
  ///
  /// In en, this message translates to:
  /// **'Reset progress, timers and Stage messages'**
  String get startOverTip;

  /// No description provided for @startOverTitle.
  ///
  /// In en, this message translates to:
  /// **'Start the service again?'**
  String get startOverTitle;

  /// No description provided for @startOverBody.
  ///
  /// In en, this message translates to:
  /// **'The current slide stays on air. Restarting resets timers and progress, restores skipped cards and clears the Stage message.'**
  String get startOverBody;

  /// No description provided for @keepGoing.
  ///
  /// In en, this message translates to:
  /// **'Keep going'**
  String get keepGoing;

  /// No description provided for @kindVideo.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get kindVideo;

  /// No description provided for @kindPicture.
  ///
  /// In en, this message translates to:
  /// **'Picture'**
  String get kindPicture;

  /// No description provided for @tileSize.
  ///
  /// In en, this message translates to:
  /// **'Slide preview size'**
  String get tileSize;

  /// No description provided for @tileMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium previews'**
  String get tileMedium;

  /// No description provided for @slideNumber.
  ///
  /// In en, this message translates to:
  /// **'slide {n}'**
  String slideNumber(int n);

  /// No description provided for @onAir.
  ///
  /// In en, this message translates to:
  /// **'On air'**
  String get onAir;

  /// No description provided for @screenAudience.
  ///
  /// In en, this message translates to:
  /// **'Audience'**
  String get screenAudience;

  /// No description provided for @screenBroadcast.
  ///
  /// In en, this message translates to:
  /// **'Broadcast'**
  String get screenBroadcast;

  /// No description provided for @screenStage.
  ///
  /// In en, this message translates to:
  /// **'Stage'**
  String get screenStage;

  /// No description provided for @asOnAir.
  ///
  /// In en, this message translates to:
  /// **'{name} as it is on air'**
  String asOnAir(String name);

  /// No description provided for @arrangement.
  ///
  /// In en, this message translates to:
  /// **'Arrangement'**
  String get arrangement;

  /// No description provided for @groupOnAir.
  ///
  /// In en, this message translates to:
  /// **'{name}: on air'**
  String groupOnAir(String name);

  /// No description provided for @clickJumps.
  ///
  /// In en, this message translates to:
  /// **'Jump to this position'**
  String get clickJumps;

  /// No description provided for @countdown.
  ///
  /// In en, this message translates to:
  /// **'Countdown'**
  String get countdown;

  /// No description provided for @left.
  ///
  /// In en, this message translates to:
  /// **'left'**
  String get left;

  /// No description provided for @untilVideoEnds.
  ///
  /// In en, this message translates to:
  /// **'When the video ends'**
  String get untilVideoEnds;

  /// No description provided for @thenSpaceSends.
  ///
  /// In en, this message translates to:
  /// **'Then Space sends {name}'**
  String thenSpaceSends(String name);

  /// No description provided for @layerEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing to clear.'**
  String get layerEmpty;

  /// No description provided for @serviceStrip.
  ///
  /// In en, this message translates to:
  /// **'Service strip'**
  String get serviceStrip;

  /// No description provided for @display.
  ///
  /// In en, this message translates to:
  /// **'Display'**
  String get display;

  /// No description provided for @displayTipAuto.
  ///
  /// In en, this message translates to:
  /// **'Preset from card · {name} ({keys})'**
  String displayTipAuto(String name, String keys);

  /// No description provided for @displayTipPicked.
  ///
  /// In en, this message translates to:
  /// **'{name} until the next card ({keys})'**
  String displayTipPicked(String name, String keys);

  /// No description provided for @displayMeta.
  ///
  /// In en, this message translates to:
  /// **'Apply preset now'**
  String get displayMeta;

  /// No description provided for @presetAuto.
  ///
  /// In en, this message translates to:
  /// **'Use the card’s display settings ({name})'**
  String presetAuto(String name);

  /// No description provided for @presetAutoTip.
  ///
  /// In en, this message translates to:
  /// **'Use the live card’s layout'**
  String get presetAutoTip;

  /// No description provided for @presetTip.
  ///
  /// In en, this message translates to:
  /// **'Apply {name} until the next card'**
  String presetTip(String name);

  /// No description provided for @none.
  ///
  /// In en, this message translates to:
  /// **'none'**
  String get none;

  /// No description provided for @psWordsOverBackground.
  ///
  /// In en, this message translates to:
  /// **'words over the background'**
  String get psWordsOverBackground;

  /// No description provided for @psWordsOnBlack.
  ///
  /// In en, this message translates to:
  /// **'words on black'**
  String get psWordsOnBlack;

  /// No description provided for @psBackgroundOnly.
  ///
  /// In en, this message translates to:
  /// **'the background only'**
  String get psBackgroundOnly;

  /// No description provided for @psAudienceOff.
  ///
  /// In en, this message translates to:
  /// **'no content on Audience'**
  String get psAudienceOff;

  /// No description provided for @psStreamBand.
  ///
  /// In en, this message translates to:
  /// **'a band at the bottom of the stream'**
  String get psStreamBand;

  /// No description provided for @psStreamSame.
  ///
  /// In en, this message translates to:
  /// **'the same words on the stream'**
  String get psStreamSame;

  /// No description provided for @psStreamNothing.
  ///
  /// In en, this message translates to:
  /// **'nothing on the stream'**
  String get psStreamNothing;

  /// No description provided for @psStage.
  ///
  /// In en, this message translates to:
  /// **'{name} on Stage'**
  String psStage(String name);

  /// No description provided for @stageOnlyRow.
  ///
  /// In en, this message translates to:
  /// **'Change Stage layout'**
  String get stageOnlyRow;

  /// No description provided for @stageFollows.
  ///
  /// In en, this message translates to:
  /// **'Follow preset'**
  String get stageFollows;

  /// No description provided for @stageFollowsTip.
  ///
  /// In en, this message translates to:
  /// **'Use the Stage layout from the preset'**
  String get stageFollowsTip;

  /// No description provided for @stageOnlyTip.
  ///
  /// In en, this message translates to:
  /// **'Apply {name} only to this Stage output'**
  String stageOnlyTip(String name);

  /// No description provided for @messageTipOff.
  ///
  /// In en, this message translates to:
  /// **'Send a Stage message ({key})'**
  String messageTipOff(String key);

  /// No description provided for @messageTipOn.
  ///
  /// In en, this message translates to:
  /// **'Stage message · {text}'**
  String messageTipOn(String text);

  /// No description provided for @messageMeta.
  ///
  /// In en, this message translates to:
  /// **'Only Stage shows this message'**
  String get messageMeta;

  /// No description provided for @messageMetaOn.
  ///
  /// In en, this message translates to:
  /// **'Only on {name}'**
  String messageMetaOn(String name);

  /// No description provided for @chipSendsTip.
  ///
  /// In en, this message translates to:
  /// **'Show on Stage'**
  String get chipSendsTip;

  /// No description provided for @timer.
  ///
  /// In en, this message translates to:
  /// **'Timer'**
  String get timer;

  /// No description provided for @timerTipOff.
  ///
  /// In en, this message translates to:
  /// **'Open timers'**
  String get timerTipOff;

  /// No description provided for @timerTipOn.
  ///
  /// In en, this message translates to:
  /// **'Timer · {text}'**
  String timerTipOn(String text);

  /// No description provided for @timerMeta.
  ///
  /// In en, this message translates to:
  /// **'Stage'**
  String get timerMeta;

  /// No description provided for @timerRunning.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get timerRunning;

  /// No description provided for @timerReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get timerReady;

  /// No description provided for @timerOver.
  ///
  /// In en, this message translates to:
  /// **'Over time'**
  String get timerOver;

  /// No description provided for @resetTip.
  ///
  /// In en, this message translates to:
  /// **'Reset {name} to its start'**
  String resetTip(String name);

  /// No description provided for @audioTipOff.
  ///
  /// In en, this message translates to:
  /// **'Play music'**
  String get audioTipOff;

  /// No description provided for @audioTipOn.
  ///
  /// In en, this message translates to:
  /// **'Music and audio levels'**
  String get audioTipOn;

  /// No description provided for @audioMeta.
  ///
  /// In en, this message translates to:
  /// **'Music and video'**
  String get audioMeta;

  /// No description provided for @deviceMissingShort.
  ///
  /// In en, this message translates to:
  /// **'No device'**
  String get deviceMissingShort;

  /// No description provided for @videoSoundShort.
  ///
  /// In en, this message translates to:
  /// **'Video sound'**
  String get videoSoundShort;

  /// No description provided for @musicList.
  ///
  /// In en, this message translates to:
  /// **'Music: {name}, {n} tracks'**
  String musicList(String name, int n);

  /// No description provided for @chooseMusic.
  ///
  /// In en, this message translates to:
  /// **'Select playlist'**
  String get chooseMusic;

  /// No description provided for @playFirst.
  ///
  /// In en, this message translates to:
  /// **'Play first track'**
  String get playFirst;

  /// No description provided for @propOffTip.
  ///
  /// In en, this message translates to:
  /// **'Clear {name} from the live output'**
  String propOffTip(String name);

  /// No description provided for @videoAgain.
  ///
  /// In en, this message translates to:
  /// **'Restart video'**
  String get videoAgain;

  /// No description provided for @videoOf.
  ///
  /// In en, this message translates to:
  /// **'video {a} of {b}'**
  String videoOf(int a, int b);

  /// No description provided for @dayMon.
  ///
  /// In en, this message translates to:
  /// **'Monday'**
  String get dayMon;

  /// No description provided for @dayTue.
  ///
  /// In en, this message translates to:
  /// **'Tuesday'**
  String get dayTue;

  /// No description provided for @dayWed.
  ///
  /// In en, this message translates to:
  /// **'Wednesday'**
  String get dayWed;

  /// No description provided for @dayThu.
  ///
  /// In en, this message translates to:
  /// **'Thursday'**
  String get dayThu;

  /// No description provided for @dayFri.
  ///
  /// In en, this message translates to:
  /// **'Friday'**
  String get dayFri;

  /// No description provided for @daySat.
  ///
  /// In en, this message translates to:
  /// **'Saturday'**
  String get daySat;

  /// No description provided for @daySun.
  ///
  /// In en, this message translates to:
  /// **'Sunday'**
  String get daySun;

  /// No description provided for @newTemplateName.
  ///
  /// In en, this message translates to:
  /// **'Add template'**
  String get newTemplateName;

  /// No description provided for @newRundown.
  ///
  /// In en, this message translates to:
  /// **'Add rundown'**
  String get newRundown;

  /// No description provided for @newRundownTip.
  ///
  /// In en, this message translates to:
  /// **'Start empty or use a template'**
  String get newRundownTip;

  /// No description provided for @rundowns.
  ///
  /// In en, this message translates to:
  /// **'Rundowns'**
  String get rundowns;

  /// No description provided for @fromTemplateNamed.
  ///
  /// In en, this message translates to:
  /// **'from {name}'**
  String fromTemplateNamed(String name);

  /// No description provided for @templates.
  ///
  /// In en, this message translates to:
  /// **'Templates'**
  String get templates;

  /// No description provided for @newTemplateTip.
  ///
  /// In en, this message translates to:
  /// **'Add template'**
  String get newTemplateTip;

  /// No description provided for @templateMeta.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 segment} other{{n} segments}} · {m, plural, =1{1 card} other{{m} cards}}'**
  String templateMeta(int n, int m);

  /// No description provided for @displayPresets.
  ///
  /// In en, this message translates to:
  /// **'Display presets'**
  String get displayPresets;

  /// No description provided for @outputs.
  ///
  /// In en, this message translates to:
  /// **'Outputs'**
  String get outputs;

  /// No description provided for @archive.
  ///
  /// In en, this message translates to:
  /// **'ProPresenter archive'**
  String get archive;

  /// No description provided for @templateHead.
  ///
  /// In en, this message translates to:
  /// **'Template · Changes affect linked rundowns'**
  String get templateHead;

  /// No description provided for @archiveHead.
  ///
  /// In en, this message translates to:
  /// **'ProPresenter · Read only'**
  String get archiveHead;

  /// No description provided for @rundownHead.
  ///
  /// In en, this message translates to:
  /// **'Changes appear in Live'**
  String get rundownHead;

  /// No description provided for @fromTemplate.
  ///
  /// In en, this message translates to:
  /// **'From template'**
  String get fromTemplate;

  /// No description provided for @fromTemplateTip.
  ///
  /// In en, this message translates to:
  /// **'This card belongs to the template'**
  String get fromTemplateTip;

  /// No description provided for @removeCardTip.
  ///
  /// In en, this message translates to:
  /// **'Delete removes the card and {shortcut} restores it. Use {earlier} or {later} to move it.'**
  String removeCardTip(String shortcut, String earlier, String later);

  /// No description provided for @removeNamed.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}'**
  String removeNamed(String name);

  /// No description provided for @dropDecks.
  ///
  /// In en, this message translates to:
  /// **'Add presentation'**
  String get dropDecks;

  /// No description provided for @dropAnnouncements.
  ///
  /// In en, this message translates to:
  /// **'Add media'**
  String get dropAnnouncements;

  /// No description provided for @dropSongs.
  ///
  /// In en, this message translates to:
  /// **'Add a song or reading'**
  String get dropSongs;

  /// No description provided for @nothingOnAir.
  ///
  /// In en, this message translates to:
  /// **'Nothing on air'**
  String get nothingOnAir;

  /// No description provided for @readOnlyAudience.
  ///
  /// In en, this message translates to:
  /// **'Audience preview'**
  String get readOnlyAudience;

  /// No description provided for @slidesSentInLive.
  ///
  /// In en, this message translates to:
  /// **'Press F12 to return to Live'**
  String get slidesSentInLive;

  /// No description provided for @inspectorFromPlan.
  ///
  /// In en, this message translates to:
  /// **'From myPlan'**
  String get inspectorFromPlan;

  /// No description provided for @inspectorDestination.
  ///
  /// In en, this message translates to:
  /// **'Destination · {name}'**
  String inspectorDestination(String name);

  /// No description provided for @planReview.
  ///
  /// In en, this message translates to:
  /// **'myPlan · {count, plural, =1{1 card to review} other{{count} cards to review}}'**
  String planReview(int count);

  /// No description provided for @planMarkReviewed.
  ///
  /// In en, this message translates to:
  /// **'Mark as reviewed'**
  String get planMarkReviewed;

  /// No description provided for @fileSyncQueue.
  ///
  /// In en, this message translates to:
  /// **'File sync'**
  String get fileSyncQueue;

  /// No description provided for @fileSyncDown.
  ///
  /// In en, this message translates to:
  /// **'To booth'**
  String get fileSyncDown;

  /// No description provided for @fileSyncUp.
  ///
  /// In en, this message translates to:
  /// **'To myPlan'**
  String get fileSyncUp;

  /// No description provided for @fileSyncQueued.
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get fileSyncQueued;

  /// No description provided for @fileSyncRetry.
  ///
  /// In en, this message translates to:
  /// **'Waiting to retry'**
  String get fileSyncRetry;

  /// No description provided for @fileSyncWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for connection'**
  String get fileSyncWaiting;

  /// No description provided for @fileSyncPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused during Live'**
  String get fileSyncPaused;

  /// No description provided for @fileSyncChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking file'**
  String get fileSyncChecking;

  /// No description provided for @fileSyncPlacing.
  ///
  /// In en, this message translates to:
  /// **'Preparing card'**
  String get fileSyncPlacing;

  /// No description provided for @fileSyncSelected.
  ///
  /// In en, this message translates to:
  /// **'myPlan will fill this card automatically.'**
  String get fileSyncSelected;

  /// No description provided for @fileSyncReserved.
  ///
  /// In en, this message translates to:
  /// **'myPlan is filling this card. You can edit other cards.'**
  String get fileSyncReserved;

  /// No description provided for @planReviewed.
  ///
  /// In en, this message translates to:
  /// **'Reviewed'**
  String get planReviewed;

  /// No description provided for @planReviewLocal.
  ///
  /// In en, this message translates to:
  /// **'Mark as reviewed for this session'**
  String get planReviewLocal;

  /// No description provided for @planReviewAgain.
  ///
  /// In en, this message translates to:
  /// **'Mark for review again'**
  String get planReviewAgain;

  /// No description provided for @inspectorOptions.
  ///
  /// In en, this message translates to:
  /// **'Card settings'**
  String get inspectorOptions;

  /// No description provided for @inspectorAppearance.
  ///
  /// In en, this message translates to:
  /// **'Card appearance'**
  String get inspectorAppearance;

  /// No description provided for @inspectorFollow.
  ///
  /// In en, this message translates to:
  /// **'Use segment timing · {time}'**
  String inspectorFollow(String time);

  /// No description provided for @inspectorResetLayout.
  ///
  /// In en, this message translates to:
  /// **'This removes the custom layout from this card. Other cards stay the same.'**
  String get inspectorResetLayout;

  /// No description provided for @inspectorTiming.
  ///
  /// In en, this message translates to:
  /// **'Slide timing'**
  String get inspectorTiming;

  /// No description provided for @inspectorPresetScope.
  ///
  /// In en, this message translates to:
  /// **'Saving this preset changes every card that uses it'**
  String get inspectorPresetScope;

  /// No description provided for @inspectorPreviewUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Preview unavailable'**
  String get inspectorPreviewUnavailable;

  /// No description provided for @inspectorItem.
  ///
  /// In en, this message translates to:
  /// **'Card details'**
  String get inspectorItem;

  /// No description provided for @inspectorLibrary.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get inspectorLibrary;

  /// No description provided for @inspectorLibraryTip.
  ///
  /// In en, this message translates to:
  /// **'Add content to the rundown'**
  String get inspectorLibraryTip;

  /// No description provided for @inspectorEditHint.
  ///
  /// In en, this message translates to:
  /// **'Select a card in the rundown to edit it'**
  String get inspectorEditHint;

  /// No description provided for @inspectorEmpty.
  ///
  /// In en, this message translates to:
  /// **'Select a card in the rundown'**
  String get inspectorEmpty;

  /// No description provided for @inSegment.
  ///
  /// In en, this message translates to:
  /// **'in {name}'**
  String inSegment(String name);

  /// No description provided for @editInTemplate.
  ///
  /// In en, this message translates to:
  /// **'Edit in template'**
  String get editInTemplate;

  /// No description provided for @asAudienceShows.
  ///
  /// In en, this message translates to:
  /// **'Card preview'**
  String get asAudienceShows;

  /// No description provided for @thePicture.
  ///
  /// In en, this message translates to:
  /// **'the picture'**
  String get thePicture;

  /// No description provided for @firstSlideOn.
  ///
  /// In en, this message translates to:
  /// **'{name} · First slide on Audience'**
  String firstSlideOn(String name);

  /// No description provided for @change.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get change;

  /// No description provided for @changeDisplayTip.
  ///
  /// In en, this message translates to:
  /// **'Open preset'**
  String get changeDisplayTip;

  /// No description provided for @background.
  ///
  /// In en, this message translates to:
  /// **'Background'**
  String get background;

  /// No description provided for @backgroundNoneMedia.
  ///
  /// In en, this message translates to:
  /// **'None · Full screen'**
  String get backgroundNoneMedia;

  /// No description provided for @backgroundNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get backgroundNone;

  /// No description provided for @inLive.
  ///
  /// In en, this message translates to:
  /// **'In Live'**
  String get inLive;

  /// No description provided for @inLiveSentence.
  ///
  /// In en, this message translates to:
  /// **'In {name}. Select the card in Live to show it.'**
  String inLiveSentence(String name);

  /// No description provided for @slidesTitle.
  ///
  /// In en, this message translates to:
  /// **'Slides'**
  String get slidesTitle;

  /// No description provided for @libraryHint.
  ///
  /// In en, this message translates to:
  /// **'Search library'**
  String get libraryHint;

  /// No description provided for @libraryImportFile.
  ///
  /// In en, this message translates to:
  /// **'Import file…'**
  String get libraryImportFile;

  /// No description provided for @libraryAddsTo.
  ///
  /// In en, this message translates to:
  /// **'Add to the end of the segment without going live'**
  String get libraryAddsTo;

  /// No description provided for @importDeck.
  ///
  /// In en, this message translates to:
  /// **'Import PDF or PowerPoint…'**
  String get importDeck;

  /// No description provided for @add.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get add;

  /// No description provided for @addTip.
  ///
  /// In en, this message translates to:
  /// **'Add to the rundown without going live'**
  String get addTip;

  /// No description provided for @displayPreset.
  ///
  /// In en, this message translates to:
  /// **'Display preset'**
  String get displayPreset;

  /// No description provided for @stageKeepsOwn.
  ///
  /// In en, this message translates to:
  /// **'Layout unchanged'**
  String get stageKeepsOwn;

  /// No description provided for @presetApplyLine.
  ///
  /// In en, this message translates to:
  /// **'Select Apply to update the screens'**
  String get presetApplyLine;

  /// No description provided for @editLyricsAction.
  ///
  /// In en, this message translates to:
  /// **'Edit lyrics'**
  String get editLyricsAction;

  /// No description provided for @editSlidesAction.
  ///
  /// In en, this message translates to:
  /// **'Edit slides'**
  String get editSlidesAction;

  /// No description provided for @addMedia.
  ///
  /// In en, this message translates to:
  /// **'Add media…'**
  String get addMedia;

  /// No description provided for @addMediaTitle.
  ///
  /// In en, this message translates to:
  /// **'Add media'**
  String get addMediaTitle;

  /// No description provided for @replace.
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get replace;

  /// No description provided for @replaceMediaTip.
  ///
  /// In en, this message translates to:
  /// **'Replace media on this card. Live stays unchanged.'**
  String get replaceMediaTip;

  /// No description provided for @replaceBackgroundTip.
  ///
  /// In en, this message translates to:
  /// **'Replace this background on all slides that use it in this song'**
  String get replaceBackgroundTip;

  /// No description provided for @addSegment.
  ///
  /// In en, this message translates to:
  /// **'Add segment'**
  String get addSegment;

  /// No description provided for @newSegmentName.
  ///
  /// In en, this message translates to:
  /// **'New segment'**
  String get newSegmentName;

  /// No description provided for @segmentAdded.
  ///
  /// In en, this message translates to:
  /// **'Segment added'**
  String get segmentAdded;

  /// No description provided for @segmentUndoChanged.
  ///
  /// In en, this message translates to:
  /// **'Segments changed. Check the order before editing.'**
  String get segmentUndoChanged;

  /// No description provided for @segmentName.
  ///
  /// In en, this message translates to:
  /// **'Segment name'**
  String get segmentName;

  /// No description provided for @rdRenameCard.
  ///
  /// In en, this message translates to:
  /// **'Rename card'**
  String get rdRenameCard;

  /// No description provided for @rdCardTitle.
  ///
  /// In en, this message translates to:
  /// **'Card title'**
  String get rdCardTitle;

  /// No description provided for @rdRenameSegment.
  ///
  /// In en, this message translates to:
  /// **'Rename segment'**
  String get rdRenameSegment;

  /// No description provided for @rdRenameService.
  ///
  /// In en, this message translates to:
  /// **'Rename service'**
  String get rdRenameService;

  /// No description provided for @rdRenameTemplate.
  ///
  /// In en, this message translates to:
  /// **'Rename template'**
  String get rdRenameTemplate;

  /// No description provided for @rdSaveTitle.
  ///
  /// In en, this message translates to:
  /// **'Save name'**
  String get rdSaveTitle;

  /// No description provided for @rdUseSource.
  ///
  /// In en, this message translates to:
  /// **'Use original title'**
  String get rdUseSource;

  /// No description provided for @rdCardTitleHint.
  ///
  /// In en, this message translates to:
  /// **'myPlan also shows this title. The library stays the same.'**
  String get rdCardTitleHint;

  /// No description provided for @rdTemplateTitleHint.
  ///
  /// In en, this message translates to:
  /// **'This changes the title in every service that uses this template card'**
  String get rdTemplateTitleHint;

  /// No description provided for @rdMissingTitle.
  ///
  /// In en, this message translates to:
  /// **'Enter a name'**
  String get rdMissingTitle;

  /// No description provided for @rdTitleLimit.
  ///
  /// In en, this message translates to:
  /// **'Use up to 160 characters'**
  String get rdTitleLimit;

  /// No description provided for @rdTitleConflict.
  ///
  /// In en, this message translates to:
  /// **'This name or its source changed. Check the current name before you try again.'**
  String get rdTitleConflict;

  /// No description provided for @rdCurrentTitle.
  ///
  /// In en, this message translates to:
  /// **'The saved name is now “{name}”'**
  String rdCurrentTitle(String name);

  /// No description provided for @rdNameDraft.
  ///
  /// In en, this message translates to:
  /// **'Title draft available'**
  String get rdNameDraft;

  /// No description provided for @rdKeepSavedName.
  ///
  /// In en, this message translates to:
  /// **'Keep saved name'**
  String get rdKeepSavedName;

  /// No description provided for @rdReplaceName.
  ///
  /// In en, this message translates to:
  /// **'Replace with draft'**
  String get rdReplaceName;

  /// No description provided for @rdChangedSource.
  ///
  /// In en, this message translates to:
  /// **'The source changed. Copy any text you need before closing this draft.'**
  String get rdChangedSource;

  /// No description provided for @rdNameUnconfirmed.
  ///
  /// In en, this message translates to:
  /// **'The booth has not confirmed this name. Your draft is still here.'**
  String get rdNameUnconfirmed;

  /// No description provided for @rdRetryName.
  ///
  /// In en, this message translates to:
  /// **'Retry save'**
  String get rdRetryName;

  /// No description provided for @rdNameConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Name confirmed at the booth'**
  String get rdNameConfirmed;

  /// No description provided for @rdNameSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving name…'**
  String get rdNameSaving;

  /// No description provided for @rdTitleSaved.
  ///
  /// In en, this message translates to:
  /// **'Card title saved'**
  String get rdTitleSaved;

  /// No description provided for @segmentRenamed.
  ///
  /// In en, this message translates to:
  /// **'Segment name saved'**
  String get segmentRenamed;

  /// No description provided for @segmentRenameTip.
  ///
  /// In en, this message translates to:
  /// **'Rename segment'**
  String get segmentRenameTip;

  /// No description provided for @segmentRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get segmentRename;

  /// No description provided for @segmentRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove segment'**
  String get segmentRemove;

  /// No description provided for @segmentActions.
  ///
  /// In en, this message translates to:
  /// **'Actions for {name}'**
  String segmentActions(String name);

  /// No description provided for @cardShortcut.
  ///
  /// In en, this message translates to:
  /// **'{action} · Double-click the card'**
  String cardShortcut(String action);

  /// No description provided for @cardEarlier.
  ///
  /// In en, this message translates to:
  /// **'Move earlier'**
  String get cardEarlier;

  /// No description provided for @cardLater.
  ///
  /// In en, this message translates to:
  /// **'Move later'**
  String get cardLater;

  /// No description provided for @cardUp.
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get cardUp;

  /// No description provided for @cardDown.
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get cardDown;

  /// No description provided for @segmentUp.
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get segmentUp;

  /// No description provided for @segmentDown.
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get segmentDown;

  /// No description provided for @segmentMoved.
  ///
  /// In en, this message translates to:
  /// **'{name} moved'**
  String segmentMoved(String name);

  /// No description provided for @segmentRemoveTip.
  ///
  /// In en, this message translates to:
  /// **'Remove this segment and its cards. Undo restores them.'**
  String get segmentRemoveTip;

  /// No description provided for @segmentKeepTip.
  ///
  /// In en, this message translates to:
  /// **'Remove template cards in the template'**
  String get segmentKeepTip;

  /// No description provided for @segmentRemoved.
  ///
  /// In en, this message translates to:
  /// **'{name} removed'**
  String segmentRemoved(String name);

  /// No description provided for @lyricCheck.
  ///
  /// In en, this message translates to:
  /// **'Refine lyrics'**
  String get lyricCheck;

  /// No description provided for @lyricScopeWords.
  ///
  /// In en, this message translates to:
  /// **'Check words and spelling'**
  String get lyricScopeWords;

  /// No description provided for @lyricChorusReason.
  ///
  /// In en, this message translates to:
  /// **'This occurs {n} times in the song. Mark all occurrences as the chorus?'**
  String lyricChorusReason(int n);

  /// No description provided for @lyricRename.
  ///
  /// In en, this message translates to:
  /// **'Change the label to “{name}”?'**
  String lyricRename(String name);

  /// No description provided for @lyricKeepLabelTip.
  ///
  /// In en, this message translates to:
  /// **'Keep. Keeps the current label. The lyrics do not change.'**
  String get lyricKeepLabelTip;

  /// No description provided for @lyricAcceptLabelTip.
  ///
  /// In en, this message translates to:
  /// **'Accept. Changes the label in this song to “{name}”. The lyrics and song order stay the same.'**
  String lyricAcceptLabelTip(String name);

  /// No description provided for @lyricScopeSlides.
  ///
  /// In en, this message translates to:
  /// **'Fit lyrics to slides'**
  String get lyricScopeSlides;

  /// No description provided for @lyricReviewDone.
  ///
  /// In en, this message translates to:
  /// **'No changes suggested'**
  String get lyricReviewDone;

  /// No description provided for @lyricChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking lyric references…'**
  String get lyricChecking;

  /// No description provided for @lyricReferenceMatched.
  ///
  /// In en, this message translates to:
  /// **'Reference matched'**
  String get lyricReferenceMatched;

  /// No description provided for @lyricReferenceNoMatch.
  ///
  /// In en, this message translates to:
  /// **'No matching reference'**
  String get lyricReferenceNoMatch;

  /// No description provided for @lyricReferenceUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The online lyric service is unavailable. Try again.'**
  String get lyricReferenceUnavailable;

  /// No description provided for @lyricUnchecked.
  ///
  /// In en, this message translates to:
  /// **'Not checked'**
  String get lyricUnchecked;

  /// No description provided for @lyricUncheckedSave.
  ///
  /// In en, this message translates to:
  /// **'No internet. Save the song now. Check the lyrics later.'**
  String get lyricUncheckedSave;

  /// No description provided for @planFindUnchecked.
  ///
  /// In en, this message translates to:
  /// **'Lyrics not checked. Connect to the internet. Then select Refine lyrics.'**
  String get planFindUnchecked;

  /// No description provided for @lyricInternetUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Internet connection unavailable. Reconnect and select Refine lyrics.'**
  String get lyricInternetUnavailable;

  /// No description provided for @lyricReviewChanged.
  ///
  /// In en, this message translates to:
  /// **'Lyrics changed. Check again.'**
  String get lyricReviewChanged;

  /// No description provided for @verseNumbers.
  ///
  /// In en, this message translates to:
  /// **'Verse numbers'**
  String get verseNumbers;

  /// No description provided for @translationInReference.
  ///
  /// In en, this message translates to:
  /// **'Translation in reference'**
  String get translationInReference;

  /// No description provided for @scriptureFormat.
  ///
  /// In en, this message translates to:
  /// **'Verse format'**
  String get scriptureFormat;

  /// No description provided for @picScript.
  ///
  /// In en, this message translates to:
  /// **'PIC manuscript'**
  String get picScript;

  /// No description provided for @picScriptHint.
  ///
  /// In en, this message translates to:
  /// **'Enter the reading here. Prepare the slides separately.'**
  String get picScriptHint;

  /// No description provided for @picScriptSaved.
  ///
  /// In en, this message translates to:
  /// **'Manuscript saved. Slides unchanged.'**
  String get picScriptSaved;

  /// No description provided for @picScriptLimit.
  ///
  /// In en, this message translates to:
  /// **'Use 20,000 characters or fewer.'**
  String get picScriptLimit;

  /// No description provided for @sungSaved.
  ///
  /// In en, this message translates to:
  /// **'Singing language saved for this card.'**
  String get sungSaved;

  /// No description provided for @speakerTopic.
  ///
  /// In en, this message translates to:
  /// **'Title or topic'**
  String get speakerTopic;

  /// No description provided for @speakerTopicHint.
  ///
  /// In en, this message translates to:
  /// **'Sermon, seminar or session title'**
  String get speakerTopicHint;

  /// No description provided for @speakerSaved.
  ///
  /// In en, this message translates to:
  /// **'Speaker and title saved for this card.'**
  String get speakerSaved;

  /// No description provided for @deleteRundown.
  ///
  /// In en, this message translates to:
  /// **'Delete rundown'**
  String get deleteRundown;

  /// No description provided for @deleteTemplate.
  ///
  /// In en, this message translates to:
  /// **'Delete template'**
  String get deleteTemplate;

  /// No description provided for @deleteRequested.
  ///
  /// In en, this message translates to:
  /// **'Delete requested'**
  String get deleteRequested;

  /// No description provided for @deleteRequestedBy.
  ///
  /// In en, this message translates to:
  /// **'{name} asked to delete this rundown.'**
  String deleteRequestedBy(String name);

  /// No description provided for @deleteRequestKeep.
  ///
  /// In en, this message translates to:
  /// **'Keep rundown'**
  String get deleteRequestKeep;

  /// No description provided for @deleteRequestKept.
  ///
  /// In en, this message translates to:
  /// **'Kept “{name}”.'**
  String deleteRequestKept(String name);

  /// No description provided for @deleteLibrarySource.
  ///
  /// In en, this message translates to:
  /// **'Delete from Library'**
  String get deleteLibrarySource;

  /// No description provided for @deleteRundownBody.
  ///
  /// In en, this message translates to:
  /// **'The template and all Library content will stay. You cannot undo this action.'**
  String get deleteRundownBody;

  /// No description provided for @deleteTemplateBody.
  ///
  /// In en, this message translates to:
  /// **'Existing rundowns will keep their cards and layouts. You cannot undo this action.'**
  String get deleteTemplateBody;

  /// No description provided for @deleteSourceBody.
  ///
  /// In en, this message translates to:
  /// **'This removes the source and all its slides from the Library. You cannot undo this action.'**
  String get deleteSourceBody;

  /// No description provided for @deleteDocumentTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete “{name}”?'**
  String deleteDocumentTitle(String name);

  /// No description provided for @deleteDocumentActions.
  ///
  /// In en, this message translates to:
  /// **'Actions for {name}'**
  String deleteDocumentActions(String name);

  /// No description provided for @deleteDocumentDone.
  ///
  /// In en, this message translates to:
  /// **'Deleted “{name}”.'**
  String deleteDocumentDone(String name);

  /// No description provided for @deleteDocumentLive.
  ///
  /// In en, this message translates to:
  /// **'Still in use in Live. End Live before deleting.'**
  String get deleteDocumentLive;

  /// No description provided for @deleteSourceInUse.
  ///
  /// In en, this message translates to:
  /// **'Remove the source from “{name}” before deleting it from the Library.'**
  String deleteSourceInUse(String name);

  /// No description provided for @deleteSourceLinked.
  ///
  /// In en, this message translates to:
  /// **'A rundown, template or playlist still uses this source.'**
  String get deleteSourceLinked;

  /// No description provided for @deleteDocumentChanged.
  ///
  /// In en, this message translates to:
  /// **'The item changed. Check it again before deleting.'**
  String get deleteDocumentChanged;

  /// No description provided for @deleteDocumentFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not confirm deletion. Check the connection and the list.'**
  String get deleteDocumentFailed;

  /// No description provided for @lyricCheckerBusy.
  ///
  /// In en, this message translates to:
  /// **'Another lyric check is running. Wait for it to finish, then select Refine lyrics.'**
  String get lyricCheckerBusy;

  /// No description provided for @lyricRulesUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Spelling rules have not loaded. Check the installation if this continues.'**
  String get lyricRulesUnavailable;

  /// No description provided for @lyricReviewFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not check lyrics. Try again.'**
  String get lyricReviewFailed;

  /// No description provided for @libraryMediaAll.
  ///
  /// In en, this message translates to:
  /// **'All media'**
  String get libraryMediaAll;

  /// No description provided for @libraryMediaBackgrounds.
  ///
  /// In en, this message translates to:
  /// **'Backgrounds'**
  String get libraryMediaBackgrounds;

  /// No description provided for @librarySongArt.
  ///
  /// In en, this message translates to:
  /// **'Background collection'**
  String get librarySongArt;

  /// No description provided for @libraryBackgroundFiles.
  ///
  /// In en, this message translates to:
  /// **'Background files'**
  String get libraryBackgroundFiles;

  /// No description provided for @tabSongArtTip.
  ///
  /// In en, this message translates to:
  /// **'Background collection. Shows the backgrounds that come with the app and the ones your church made. The screens do not change.'**
  String get tabSongArtTip;

  /// No description provided for @tabBackgroundFilesTip.
  ///
  /// In en, this message translates to:
  /// **'Background files. Shows the pictures and videos that you imported as backgrounds. The screens do not change.'**
  String get tabBackgroundFilesTip;

  /// No description provided for @libraryMediaStandalone.
  ///
  /// In en, this message translates to:
  /// **'Posters & videos'**
  String get libraryMediaStandalone;

  /// No description provided for @libraryImportBackground.
  ///
  /// In en, this message translates to:
  /// **'Import background'**
  String get libraryImportBackground;

  /// No description provided for @libraryNoBackgrounds.
  ///
  /// In en, this message translates to:
  /// **'No background files yet'**
  String get libraryNoBackgrounds;

  /// No description provided for @libraryMediaMotion.
  ///
  /// In en, this message translates to:
  /// **'Motion background'**
  String get libraryMediaMotion;

  /// No description provided for @libraryMediaStill.
  ///
  /// In en, this message translates to:
  /// **'Still background'**
  String get libraryMediaStill;

  /// No description provided for @clipEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit playback'**
  String get clipEdit;

  /// No description provided for @clipApply.
  ///
  /// In en, this message translates to:
  /// **'Apply to card'**
  String get clipApply;

  /// No description provided for @clipScope.
  ///
  /// In en, this message translates to:
  /// **'Changes apply the next time this card goes live'**
  String get clipScope;

  /// No description provided for @clipDefaults.
  ///
  /// In en, this message translates to:
  /// **'Use playback defaults'**
  String get clipDefaults;

  /// No description provided for @clipSaved.
  ///
  /// In en, this message translates to:
  /// **'Card playback saved'**
  String get clipSaved;

  /// No description provided for @clipChanged.
  ///
  /// In en, this message translates to:
  /// **'The file or settings changed. Reopen the card.'**
  String get clipChanged;

  /// No description provided for @clipFraming.
  ///
  /// In en, this message translates to:
  /// **'Frame'**
  String get clipFraming;

  /// No description provided for @clipFit.
  ///
  /// In en, this message translates to:
  /// **'Fit'**
  String get clipFit;

  /// No description provided for @clipFill.
  ///
  /// In en, this message translates to:
  /// **'Fill'**
  String get clipFill;

  /// No description provided for @clipFitTip.
  ///
  /// In en, this message translates to:
  /// **'Show the full image'**
  String get clipFitTip;

  /// No description provided for @clipFillTip.
  ///
  /// In en, this message translates to:
  /// **'Crop the edges to fill the screen'**
  String get clipFillTip;

  /// No description provided for @clipAfter.
  ///
  /// In en, this message translates to:
  /// **'At video end'**
  String get clipAfter;

  /// No description provided for @clipHold.
  ///
  /// In en, this message translates to:
  /// **'Hold last frame'**
  String get clipHold;

  /// No description provided for @clipLoop.
  ///
  /// In en, this message translates to:
  /// **'Loop clip'**
  String get clipLoop;

  /// No description provided for @clipNext.
  ///
  /// In en, this message translates to:
  /// **'Trigger next cue'**
  String get clipNext;

  /// No description provided for @clipAdvanceTip.
  ///
  /// In en, this message translates to:
  /// **'The next cue goes on air automatically'**
  String get clipAdvanceTip;

  /// No description provided for @clipTrim.
  ///
  /// In en, this message translates to:
  /// **'Trim'**
  String get clipTrim;

  /// No description provided for @clipZoomIn.
  ///
  /// In en, this message translates to:
  /// **'Zoom to selection'**
  String get clipZoomIn;

  /// No description provided for @clipZoomOut.
  ///
  /// In en, this message translates to:
  /// **'Show full timeline'**
  String get clipZoomOut;

  /// No description provided for @clipPlaySelection.
  ///
  /// In en, this message translates to:
  /// **'Play clip'**
  String get clipPlaySelection;

  /// No description provided for @clipPlayFromHere.
  ///
  /// In en, this message translates to:
  /// **'Play from here'**
  String get clipPlayFromHere;

  /// No description provided for @clipResume.
  ///
  /// In en, this message translates to:
  /// **'Resume clip'**
  String get clipResume;

  /// No description provided for @clipReplay.
  ///
  /// In en, this message translates to:
  /// **'Replay clip'**
  String get clipReplay;

  /// No description provided for @clipGoStart.
  ///
  /// In en, this message translates to:
  /// **'Go to clip start'**
  String get clipGoStart;

  /// No description provided for @clipGoEnd.
  ///
  /// In en, this message translates to:
  /// **'Go to clip end'**
  String get clipGoEnd;

  /// No description provided for @clipPreviewSilent.
  ///
  /// In en, this message translates to:
  /// **'Silent preview'**
  String get clipPreviewSilent;

  /// No description provided for @clipPosition.
  ///
  /// In en, this message translates to:
  /// **'Preview position'**
  String get clipPosition;

  /// No description provided for @clipMarkStart.
  ///
  /// In en, this message translates to:
  /// **'Start here'**
  String get clipMarkStart;

  /// No description provided for @clipMarkEnd.
  ///
  /// In en, this message translates to:
  /// **'End here'**
  String get clipMarkEnd;

  /// No description provided for @clipSeekHint.
  ///
  /// In en, this message translates to:
  /// **'Select a point to preview it. Drag the ends to trim the clip.'**
  String get clipSeekHint;

  /// No description provided for @clipNeedsBooth.
  ///
  /// In en, this message translates to:
  /// **'Move the marker to see a frame. Update the booth app to play the clip on the web.'**
  String get clipNeedsBooth;

  /// No description provided for @clipPreviewRetry.
  ///
  /// In en, this message translates to:
  /// **'Preview stopped. Try to play the clip again.'**
  String get clipPreviewRetry;

  /// No description provided for @clipIn.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get clipIn;

  /// No description provided for @clipOut.
  ///
  /// In en, this message translates to:
  /// **'End'**
  String get clipOut;

  /// No description provided for @clipFormat.
  ///
  /// In en, this message translates to:
  /// **'Use minutes and seconds, for example 1:24.5'**
  String get clipFormat;

  /// No description provided for @clipRangeError.
  ///
  /// In en, this message translates to:
  /// **'Set the end after the start and within the video.'**
  String get clipRangeError;

  /// No description provided for @clipVolume.
  ///
  /// In en, this message translates to:
  /// **'Volume (%)'**
  String get clipVolume;

  /// No description provided for @clipFade.
  ///
  /// In en, this message translates to:
  /// **'Audio fade (ms)'**
  String get clipFade;

  /// No description provided for @clipAudioRange.
  ///
  /// In en, this message translates to:
  /// **'Volume 0–150%. Fade 0–5000 ms.'**
  String get clipAudioRange;

  /// No description provided for @clipMuted.
  ///
  /// In en, this message translates to:
  /// **'Muted'**
  String get clipMuted;

  /// No description provided for @clipNoAudio.
  ///
  /// In en, this message translates to:
  /// **'No audio track'**
  String get clipNoAudio;

  /// No description provided for @clipRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry preview'**
  String get clipRetry;

  /// No description provided for @clipUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Preview unavailable'**
  String get clipUnavailable;

  /// No description provided for @clipDecode.
  ///
  /// In en, this message translates to:
  /// **'Can’t read file'**
  String get clipDecode;

  /// No description provided for @clipInvalid.
  ///
  /// In en, this message translates to:
  /// **'Check the trim points'**
  String get clipInvalid;

  /// No description provided for @clipFindDecode.
  ///
  /// In en, this message translates to:
  /// **'Cannot read “{file}”. Choose another file.'**
  String clipFindDecode(String file);

  /// No description provided for @clipFindRange.
  ///
  /// In en, this message translates to:
  /// **'Trim points exceed “{file}”. Adjust playback.'**
  String clipFindRange(String file);

  /// No description provided for @clipReplace.
  ///
  /// In en, this message translates to:
  /// **'Replace file'**
  String get clipReplace;

  /// No description provided for @clipReplaceFor.
  ///
  /// In en, this message translates to:
  /// **'Replace file on “{name}”'**
  String clipReplaceFor(String name);

  /// No description provided for @clipReplaceHint.
  ///
  /// In en, this message translates to:
  /// **'Changing between picture and video resets playback on this card'**
  String get clipReplaceHint;

  /// No description provided for @clipReplaceRange.
  ///
  /// In en, this message translates to:
  /// **'The new video plays in full. Other playback settings stay the same.'**
  String get clipReplaceRange;

  /// No description provided for @clipReplaceKeep.
  ///
  /// In en, this message translates to:
  /// **'This card keeps its playback settings'**
  String get clipReplaceKeep;

  /// No description provided for @clipReplaced.
  ///
  /// In en, this message translates to:
  /// **'File replaced'**
  String get clipReplaced;

  /// No description provided for @clipNewFileLive.
  ///
  /// In en, this message translates to:
  /// **'Show new file live'**
  String get clipNewFileLive;

  /// No description provided for @clipReplacement.
  ///
  /// In en, this message translates to:
  /// **'New file · {file}'**
  String clipReplacement(String file);

  /// No description provided for @clipReview.
  ///
  /// In en, this message translates to:
  /// **'Check the file before playback'**
  String get clipReview;

  /// No description provided for @clipReviewOutput.
  ///
  /// In en, this message translates to:
  /// **'Preview on {name}'**
  String clipReviewOutput(String name);

  /// No description provided for @clipLength.
  ///
  /// In en, this message translates to:
  /// **'Clip length'**
  String get clipLength;

  /// No description provided for @clipUnknownLength.
  ///
  /// In en, this message translates to:
  /// **'Duration unknown. Play from the start.'**
  String get clipUnknownLength;

  /// No description provided for @clipLiveSaved.
  ///
  /// In en, this message translates to:
  /// **'The card has new settings. Replay uses the current clip.'**
  String get clipLiveSaved;

  /// No description provided for @pictureLiveSaved.
  ///
  /// In en, this message translates to:
  /// **'Changes to the picture apply the next time the card goes live'**
  String get pictureLiveSaved;

  /// No description provided for @clipPlaySaved.
  ///
  /// In en, this message translates to:
  /// **'Show new version live'**
  String get clipPlaySaved;

  /// No description provided for @clipSavedRange.
  ///
  /// In en, this message translates to:
  /// **'Saved · {start}–{end}'**
  String clipSavedRange(String start, String end);

  /// No description provided for @clipToEnd.
  ///
  /// In en, this message translates to:
  /// **'end'**
  String get clipToEnd;

  /// No description provided for @clipReplayLive.
  ///
  /// In en, this message translates to:
  /// **'Replay the clip on air'**
  String get clipReplayLive;

  /// No description provided for @clipLiveError.
  ///
  /// In en, this message translates to:
  /// **'This file did not play. Check the card in Edit.'**
  String get clipLiveError;

  /// No description provided for @clipAutomaticTarget.
  ///
  /// In en, this message translates to:
  /// **'At the end of the video, “{name}” goes on air'**
  String clipAutomaticTarget(String name);

  /// No description provided for @clipScreen.
  ///
  /// In en, this message translates to:
  /// **'Preview screen'**
  String get clipScreen;

  /// No description provided for @clipLoadError.
  ///
  /// In en, this message translates to:
  /// **'Check the file or choose another one'**
  String get clipLoadError;

  /// No description provided for @clipNoSave.
  ///
  /// In en, this message translates to:
  /// **'You can view this card. Reconnect with editing access to save.'**
  String get clipNoSave;

  /// No description provided for @segMedia.
  ///
  /// In en, this message translates to:
  /// **'Music, background & countdown'**
  String get segMedia;

  /// No description provided for @segSaved.
  ///
  /// In en, this message translates to:
  /// **'Music, background & countdown saved'**
  String get segSaved;

  /// No description provided for @segSave.
  ///
  /// In en, this message translates to:
  /// **'Save segment'**
  String get segSave;

  /// No description provided for @segChanged.
  ///
  /// In en, this message translates to:
  /// **'Segment changed. Reopen the editor.'**
  String get segChanged;

  /// No description provided for @segCurrent.
  ///
  /// In en, this message translates to:
  /// **'Changes apply the next time the card plays'**
  String get segCurrent;

  /// No description provided for @segTimingHint.
  ///
  /// In en, this message translates to:
  /// **'The new timing starts with the next card. You can also restart this card in Live.'**
  String get segTimingHint;

  /// No description provided for @segTimingAtTake.
  ///
  /// In en, this message translates to:
  /// **'The next slide uses the new timing. Select the current slide again to use it now.'**
  String get segTimingAtTake;

  /// No description provided for @segTimingOnSlide.
  ///
  /// In en, this message translates to:
  /// **'The next slide uses the new timing.'**
  String get segTimingOnSlide;

  /// No description provided for @segReplaySlide.
  ///
  /// In en, this message translates to:
  /// **'Replay slide'**
  String get segReplaySlide;

  /// No description provided for @segReplaySlideHint.
  ///
  /// In en, this message translates to:
  /// **'Show the current slide again with the saved timing.'**
  String get segReplaySlideHint;

  /// No description provided for @segMediaNext.
  ///
  /// In en, this message translates to:
  /// **'The next slide uses the changes. To show them now, apply them in Live.'**
  String get segMediaNext;

  /// No description provided for @segTimingNext.
  ///
  /// In en, this message translates to:
  /// **'The new timing starts with the next card'**
  String get segTimingNext;

  /// No description provided for @segRestartCard.
  ///
  /// In en, this message translates to:
  /// **'Restart card'**
  String get segRestartCard;

  /// No description provided for @segRestartCardHint.
  ///
  /// In en, this message translates to:
  /// **'Replay this card with the saved settings'**
  String get segRestartCardHint;

  /// No description provided for @segSaveStart.
  ///
  /// In en, this message translates to:
  /// **'Save & start countdown'**
  String get segSaveStart;

  /// No description provided for @segSaveStop.
  ///
  /// In en, this message translates to:
  /// **'Save & stop countdown'**
  String get segSaveStop;

  /// No description provided for @segSaveUpdate.
  ///
  /// In en, this message translates to:
  /// **'Save & update countdown'**
  String get segSaveUpdate;

  /// No description provided for @segLiveTimerHint.
  ///
  /// In en, this message translates to:
  /// **'This segment is live. Only the countdown changes now.'**
  String get segLiveTimerHint;

  /// No description provided for @segSavedCheckLive.
  ///
  /// In en, this message translates to:
  /// **'Segment saved. Check the countdown in Live.'**
  String get segSavedCheckLive;

  /// No description provided for @segApplyHint.
  ///
  /// In en, this message translates to:
  /// **'Save here. In Live, apply the changes now or play the next card.'**
  String get segApplyHint;

  /// No description provided for @segNextCard.
  ///
  /// In en, this message translates to:
  /// **'Applies when another card in this segment goes live'**
  String get segNextCard;

  /// No description provided for @segNeedsCard.
  ///
  /// In en, this message translates to:
  /// **'Add a card to this segment to play its media'**
  String get segNeedsCard;

  /// No description provided for @segPending.
  ///
  /// In en, this message translates to:
  /// **'Changes are not yet live'**
  String get segPending;

  /// No description provided for @segApplyNow.
  ///
  /// In en, this message translates to:
  /// **'Apply media'**
  String get segApplyNow;

  /// No description provided for @segTimerStart.
  ///
  /// In en, this message translates to:
  /// **'Start countdown'**
  String get segTimerStart;

  /// No description provided for @segTimerUpdate.
  ///
  /// In en, this message translates to:
  /// **'Update countdown'**
  String get segTimerUpdate;

  /// No description provided for @segTimerRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove countdown'**
  String get segTimerRemove;

  /// No description provided for @segScope.
  ///
  /// In en, this message translates to:
  /// **'Applies to all cards in this segment'**
  String get segScope;

  /// No description provided for @segCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy from segment'**
  String get segCopy;

  /// No description provided for @segSequence.
  ///
  /// In en, this message translates to:
  /// **'Slide & card timing'**
  String get segSequence;

  /// No description provided for @segAdvance.
  ///
  /// In en, this message translates to:
  /// **'Slide and card changes'**
  String get segAdvance;

  /// No description provided for @segWait.
  ///
  /// In en, this message translates to:
  /// **'Keep on screen'**
  String get segWait;

  /// No description provided for @segWaitVideo.
  ///
  /// In en, this message translates to:
  /// **'Hold the last frame'**
  String get segWaitVideo;

  /// No description provided for @segAfter.
  ///
  /// In en, this message translates to:
  /// **'After a set time'**
  String get segAfter;

  /// No description provided for @segTimed.
  ///
  /// In en, this message translates to:
  /// **'Advance after {time} s'**
  String segTimed(String time);

  /// No description provided for @segSlideTimed.
  ///
  /// In en, this message translates to:
  /// **'{time} s per slide'**
  String segSlideTimed(String time);

  /// No description provided for @segVideoNext.
  ///
  /// In en, this message translates to:
  /// **'Play the next card'**
  String get segVideoNext;

  /// No description provided for @segLoopClip.
  ///
  /// In en, this message translates to:
  /// **'Loop video'**
  String get segLoopClip;

  /// No description provided for @segLoopCard.
  ///
  /// In en, this message translates to:
  /// **'Loop slides'**
  String get segLoopCard;

  /// No description provided for @segFollow.
  ///
  /// In en, this message translates to:
  /// **'Use segment timing'**
  String get segFollow;

  /// No description provided for @segRule.
  ///
  /// In en, this message translates to:
  /// **'From segment · {rule}'**
  String segRule(String rule);

  /// No description provided for @segDuration.
  ///
  /// In en, this message translates to:
  /// **'Seconds per slide'**
  String get segDuration;

  /// No description provided for @segPictureSeconds.
  ///
  /// In en, this message translates to:
  /// **'Image duration (s)'**
  String get segPictureSeconds;

  /// No description provided for @segInvalidSeconds.
  ///
  /// In en, this message translates to:
  /// **'Enter a whole number from 1 to 86,400 seconds'**
  String get segInvalidSeconds;

  /// No description provided for @segPerSlide.
  ///
  /// In en, this message translates to:
  /// **'Seconds per slide'**
  String get segPerSlide;

  /// No description provided for @segPictureEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit picture playback'**
  String get segPictureEdit;

  /// No description provided for @segOverrideCount.
  ///
  /// In en, this message translates to:
  /// **'Cards with their own timing · {count}'**
  String segOverrideCount(String count);

  /// No description provided for @segMediaTiming.
  ///
  /// In en, this message translates to:
  /// **'Videos use the clip range from Edit playback'**
  String get segMediaTiming;

  /// No description provided for @segRepeat.
  ///
  /// In en, this message translates to:
  /// **'Repeat segment'**
  String get segRepeat;

  /// No description provided for @segRepeating.
  ///
  /// In en, this message translates to:
  /// **'Repeating'**
  String get segRepeating;

  /// No description provided for @segBlocksAdvance.
  ///
  /// In en, this message translates to:
  /// **'Automatic playback stops at this card'**
  String get segBlocksAdvance;

  /// No description provided for @segTemplateTiming.
  ///
  /// In en, this message translates to:
  /// **'Change the timing of this card in the template'**
  String get segTemplateTiming;

  /// No description provided for @segCheckTiming.
  ///
  /// In en, this message translates to:
  /// **'Card timing changed. Open “Music, background & countdown” again.'**
  String get segCheckTiming;

  /// No description provided for @segReplaceDraft.
  ///
  /// In en, this message translates to:
  /// **'This replaces the settings you have not saved'**
  String get segReplaceDraft;

  /// No description provided for @segResetDraft.
  ///
  /// In en, this message translates to:
  /// **'Restore the saved settings?'**
  String get segResetDraft;

  /// No description provided for @segCopyDraft.
  ///
  /// In en, this message translates to:
  /// **'Copy settings from {name}?'**
  String segCopyDraft(String name);

  /// No description provided for @segRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get segRestore;

  /// No description provided for @segWrapHint.
  ///
  /// In en, this message translates to:
  /// **'After the last card, the segment starts again'**
  String get segWrapHint;

  /// No description provided for @segStopHint.
  ///
  /// In en, this message translates to:
  /// **'The last slide stays on screen until you go to the next segment'**
  String get segStopHint;

  /// No description provided for @segAutoAdvance.
  ///
  /// In en, this message translates to:
  /// **'Play automatically'**
  String get segAutoAdvance;

  /// No description provided for @segSpaceHint.
  ///
  /// In en, this message translates to:
  /// **'In Live, press Space to show the next slide or picture'**
  String get segSpaceHint;

  /// No description provided for @segPictureTimeHint.
  ///
  /// In en, this message translates to:
  /// **'For a different duration, use Picture advance on the picture card'**
  String get segPictureTimeHint;

  /// No description provided for @segPlayOnce.
  ///
  /// In en, this message translates to:
  /// **'The next card goes on air when the clip ends'**
  String get segPlayOnce;

  /// No description provided for @segVideoStopHint.
  ///
  /// In en, this message translates to:
  /// **'No playable card follows this video in the segment. The last frame stays on screen.'**
  String get segVideoStopHint;

  /// No description provided for @segStartView.
  ///
  /// In en, this message translates to:
  /// **'Countdown start'**
  String get segStartView;

  /// No description provided for @segStartHint.
  ///
  /// In en, this message translates to:
  /// **'The preview shows the initial countdown. The timer in Live stays the same.'**
  String get segStartHint;

  /// No description provided for @segTrackLabel.
  ///
  /// In en, this message translates to:
  /// **'Track {index} of {total}'**
  String segTrackLabel(int index, int total);

  /// No description provided for @segVolumeLabel.
  ///
  /// In en, this message translates to:
  /// **'Volume {value}%'**
  String segVolumeLabel(int value);

  /// No description provided for @segMediaSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get segMediaSaved;

  /// No description provided for @segHiddenTimer.
  ///
  /// In en, this message translates to:
  /// **'Countdown hidden'**
  String get segHiddenTimer;

  /// No description provided for @segHideAtEnd.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get segHideAtEnd;

  /// No description provided for @segScreens.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 screen} other{{count} screens}}'**
  String segScreens(int count);

  /// No description provided for @segMusicCount.
  ///
  /// In en, this message translates to:
  /// **'Music · {count, plural, =1{1 track} other{{count} tracks}}'**
  String segMusicCount(int count);

  /// No description provided for @segMusicPlaying.
  ///
  /// In en, this message translates to:
  /// **'Music playing'**
  String get segMusicPlaying;

  /// No description provided for @segMusicStarting.
  ///
  /// In en, this message translates to:
  /// **'Loading music…'**
  String get segMusicStarting;

  /// No description provided for @segMusicStopped.
  ///
  /// In en, this message translates to:
  /// **'Music stopped'**
  String get segMusicStopped;

  /// No description provided for @segMusicMuted.
  ///
  /// In en, this message translates to:
  /// **'Music muted'**
  String get segMusicMuted;

  /// No description provided for @segActive.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get segActive;

  /// No description provided for @segAutoHold.
  ///
  /// In en, this message translates to:
  /// **'Waiting for operator'**
  String get segAutoHold;

  /// No description provided for @segMusic.
  ///
  /// In en, this message translates to:
  /// **'Background music'**
  String get segMusic;

  /// No description provided for @segWithMusic.
  ///
  /// In en, this message translates to:
  /// **'Play segment music'**
  String get segWithMusic;

  /// No description provided for @segMusicAcross.
  ///
  /// In en, this message translates to:
  /// **'The music continues when you change cards in this segment'**
  String get segMusicAcross;

  /// No description provided for @segChooseMusic.
  ///
  /// In en, this message translates to:
  /// **'Select track'**
  String get segChooseMusic;

  /// No description provided for @segImportMusic.
  ///
  /// In en, this message translates to:
  /// **'Add audio'**
  String get segImportMusic;

  /// No description provided for @segMusicTip.
  ///
  /// In en, this message translates to:
  /// **'Music pauses for videos with audio. It resumes after the video.'**
  String get segMusicTip;

  /// No description provided for @segMusicVolume.
  ///
  /// In en, this message translates to:
  /// **'Music volume (%)'**
  String get segMusicVolume;

  /// No description provided for @segLogo.
  ///
  /// In en, this message translates to:
  /// **'Logo'**
  String get segLogo;

  /// No description provided for @segWithLogo.
  ///
  /// In en, this message translates to:
  /// **'Show logo'**
  String get segWithLogo;

  /// No description provided for @segChooseLogo.
  ///
  /// In en, this message translates to:
  /// **'Select image'**
  String get segChooseLogo;

  /// No description provided for @reloadMedia.
  ///
  /// In en, this message translates to:
  /// **'Reload media library'**
  String get reloadMedia;

  /// No description provided for @mediaLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load the media library. Try again.'**
  String get mediaLoadFailed;

  /// No description provided for @segImportLogo.
  ///
  /// In en, this message translates to:
  /// **'Add image'**
  String get segImportLogo;

  /// No description provided for @segOpacity.
  ///
  /// In en, this message translates to:
  /// **'Logo opacity (%)'**
  String get segOpacity;

  /// No description provided for @segLogoTip.
  ///
  /// In en, this message translates to:
  /// **'Use a transparent PNG. The logo keeps its proportions.'**
  String get segLogoTip;

  /// No description provided for @segUseLibrary.
  ///
  /// In en, this message translates to:
  /// **'Add the file in “Music, background & countdown” on the booth computer'**
  String get segUseLibrary;

  /// No description provided for @segAssetError.
  ///
  /// In en, this message translates to:
  /// **'Cannot open the file. Select another file.'**
  String get segAssetError;

  /// No description provided for @segAssetEmpty.
  ///
  /// In en, this message translates to:
  /// **'No matching files'**
  String get segAssetEmpty;

  /// No description provided for @segMissingFile.
  ///
  /// In en, this message translates to:
  /// **'Missing · {name}'**
  String segMissingFile(String name);

  /// No description provided for @segPercentError.
  ///
  /// In en, this message translates to:
  /// **'Enter a value from 0 to 100'**
  String get segPercentError;

  /// No description provided for @segTimer.
  ///
  /// In en, this message translates to:
  /// **'Countdown'**
  String get segTimer;

  /// No description provided for @segWithTimer.
  ///
  /// In en, this message translates to:
  /// **'Show countdown'**
  String get segWithTimer;

  /// No description provided for @segTimerLength.
  ///
  /// In en, this message translates to:
  /// **'Duration (mm:ss)'**
  String get segTimerLength;

  /// No description provided for @segTimerLabel.
  ///
  /// In en, this message translates to:
  /// **'Caption (optional)'**
  String get segTimerLabel;

  /// No description provided for @segTimerExample.
  ///
  /// In en, this message translates to:
  /// **'Service starts in'**
  String get segTimerExample;

  /// No description provided for @segTimeError.
  ///
  /// In en, this message translates to:
  /// **'Enter a duration from 0:01 to 24:00:00'**
  String get segTimeError;

  /// No description provided for @segCaptionError.
  ///
  /// In en, this message translates to:
  /// **'Use up to 120 characters on one line'**
  String get segCaptionError;

  /// No description provided for @segTextStyle.
  ///
  /// In en, this message translates to:
  /// **'Text style'**
  String get segTextStyle;

  /// No description provided for @segTextColor.
  ///
  /// In en, this message translates to:
  /// **'Text color'**
  String get segTextColor;

  /// No description provided for @segBold.
  ///
  /// In en, this message translates to:
  /// **'Bold digits'**
  String get segBold;

  /// No description provided for @segBacking.
  ///
  /// In en, this message translates to:
  /// **'Contrast background'**
  String get segBacking;

  /// No description provided for @segPosition.
  ///
  /// In en, this message translates to:
  /// **'Position and size'**
  String get segPosition;

  /// No description provided for @segPositionReset.
  ///
  /// In en, this message translates to:
  /// **'Reset position and size'**
  String get segPositionReset;

  /// No description provided for @segRestoreSaved.
  ///
  /// In en, this message translates to:
  /// **'Restore saved segment settings'**
  String get segRestoreSaved;

  /// No description provided for @segOutput.
  ///
  /// In en, this message translates to:
  /// **'Output screen'**
  String get segOutput;

  /// No description provided for @segAll.
  ///
  /// In en, this message translates to:
  /// **'All except Stage'**
  String get segAll;

  /// No description provided for @segIndividual.
  ///
  /// In en, this message translates to:
  /// **'Choose screens'**
  String get segIndividual;

  /// No description provided for @segOneOutput.
  ///
  /// In en, this message translates to:
  /// **'Select at least one screen.'**
  String get segOneOutput;

  /// No description provided for @segOutputMissing.
  ///
  /// In en, this message translates to:
  /// **'Output unavailable. Select another screen.'**
  String get segOutputMissing;

  /// No description provided for @segLinked.
  ///
  /// In en, this message translates to:
  /// **'All outputs except Stage share this size and position'**
  String get segLinked;

  /// No description provided for @segPerOutput.
  ///
  /// In en, this message translates to:
  /// **'Set the position for each screen'**
  String get segPerOutput;

  /// No description provided for @segDrag.
  ///
  /// In en, this message translates to:
  /// **'Drag to move. Drag a handle to resize.'**
  String get segDrag;

  /// No description provided for @segKeys.
  ///
  /// In en, this message translates to:
  /// **'Arrows move 1 px. Shift moves 10 px. Ctrl resizes. Alt stops snapping.'**
  String get segKeys;

  /// No description provided for @segBlank.
  ///
  /// In en, this message translates to:
  /// **'Empty screen'**
  String get segBlank;

  /// No description provided for @segLive.
  ///
  /// In en, this message translates to:
  /// **'The segment\'s music, background and countdown stopped'**
  String get segLive;

  /// No description provided for @segControl.
  ///
  /// In en, this message translates to:
  /// **'Segment controls'**
  String get segControl;

  /// No description provided for @segPauseAdvance.
  ///
  /// In en, this message translates to:
  /// **'Pause timed changes'**
  String get segPauseAdvance;

  /// No description provided for @segResumeAdvance.
  ///
  /// In en, this message translates to:
  /// **'Resume timed changes'**
  String get segResumeAdvance;

  /// No description provided for @segAdvancePaused.
  ///
  /// In en, this message translates to:
  /// **'Slide changes paused'**
  String get segAdvancePaused;

  /// No description provided for @segSecondsLeft.
  ///
  /// In en, this message translates to:
  /// **'{time} s left'**
  String segSecondsLeft(int time);

  /// No description provided for @segPauseTimer.
  ///
  /// In en, this message translates to:
  /// **'Pause countdown'**
  String get segPauseTimer;

  /// No description provided for @segResumeTimer.
  ///
  /// In en, this message translates to:
  /// **'Resume countdown'**
  String get segResumeTimer;

  /// No description provided for @segRestartTimer.
  ///
  /// In en, this message translates to:
  /// **'Restart countdown'**
  String get segRestartTimer;

  /// No description provided for @segHideTimer.
  ///
  /// In en, this message translates to:
  /// **'Hide countdown'**
  String get segHideTimer;

  /// No description provided for @segShowTimer.
  ///
  /// In en, this message translates to:
  /// **'Show countdown'**
  String get segShowTimer;

  /// No description provided for @segEndTimer.
  ///
  /// In en, this message translates to:
  /// **'Stop countdown'**
  String get segEndTimer;

  /// No description provided for @segTimerStopped.
  ///
  /// In en, this message translates to:
  /// **'Countdown paused'**
  String get segTimerStopped;

  /// No description provided for @segHideLogo.
  ///
  /// In en, this message translates to:
  /// **'Hide logo'**
  String get segHideLogo;

  /// No description provided for @segShowLogo.
  ///
  /// In en, this message translates to:
  /// **'Show logo'**
  String get segShowLogo;

  /// No description provided for @segStopMusic.
  ///
  /// In en, this message translates to:
  /// **'Stop music'**
  String get segStopMusic;

  /// No description provided for @segPlayMusic.
  ///
  /// In en, this message translates to:
  /// **'Play music'**
  String get segPlayMusic;

  /// No description provided for @segDucked.
  ///
  /// In en, this message translates to:
  /// **'Music paused for video'**
  String get segDucked;

  /// No description provided for @segMusicPausedShort.
  ///
  /// In en, this message translates to:
  /// **'Music paused'**
  String get segMusicPausedShort;

  /// No description provided for @segMusicError.
  ///
  /// In en, this message translates to:
  /// **'Music unavailable'**
  String get segMusicError;

  /// No description provided for @segLogoError.
  ///
  /// In en, this message translates to:
  /// **'Logo unavailable'**
  String get segLogoError;

  /// No description provided for @segLast.
  ///
  /// In en, this message translates to:
  /// **'Space for next segment'**
  String get segLast;

  /// No description provided for @segPlayTracks.
  ///
  /// In en, this message translates to:
  /// **'Loop audio tracks'**
  String get segPlayTracks;

  /// No description provided for @segMusicAdd.
  ///
  /// In en, this message translates to:
  /// **'Add track'**
  String get segMusicAdd;

  /// No description provided for @segPreviousTrack.
  ///
  /// In en, this message translates to:
  /// **'Previous track'**
  String get segPreviousTrack;

  /// No description provided for @segTrackUp.
  ///
  /// In en, this message translates to:
  /// **'Move {name} up'**
  String segTrackUp(String name);

  /// No description provided for @segTrackDown.
  ///
  /// In en, this message translates to:
  /// **'Move {name} down'**
  String segTrackDown(String name);

  /// No description provided for @segTrackLimit.
  ///
  /// In en, this message translates to:
  /// **'Maximum 256 tracks'**
  String get segTrackLimit;

  /// No description provided for @segMusicLink.
  ///
  /// In en, this message translates to:
  /// **'YouTube link'**
  String get segMusicLink;

  /// No description provided for @segMusicLinkHint.
  ///
  /// In en, this message translates to:
  /// **'YouTube or YouTube Music link'**
  String get segMusicLinkHint;

  /// No description provided for @segMusicLinkAdd.
  ///
  /// In en, this message translates to:
  /// **'Add the tracks from the link'**
  String get segMusicLinkAdd;

  /// No description provided for @segMusicLinkAddTip.
  ///
  /// In en, this message translates to:
  /// **'Add the tracks from the link. Adds the songs of the link to the end of the music list. Nothing is saved until you save the segment.'**
  String get segMusicLinkAddTip;

  /// No description provided for @segMusicLinkTip.
  ///
  /// In en, this message translates to:
  /// **'Use a song, playlist or album link. The booth downloads the songs first and plays them without the internet.'**
  String get segMusicLinkTip;

  /// No description provided for @segMusicDownloading.
  ///
  /// In en, this message translates to:
  /// **'YouTube songs are downloading · {ready} of {total} ready'**
  String segMusicDownloading(int ready, int total);

  /// No description provided for @segMusicFailed.
  ///
  /// In en, this message translates to:
  /// **'Cannot download · {title}. The booth tries again.'**
  String segMusicFailed(String title);

  /// No description provided for @segMusicLinkAdded.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{The list already has every track from this link} =1{1 track added} other{{count} tracks added}}'**
  String segMusicLinkAdded(int count);

  /// No description provided for @segMusicLinkFailed.
  ///
  /// In en, this message translates to:
  /// **'The booth cannot open this link. Check the link and the internet connection of the booth.'**
  String get segMusicLinkFailed;

  /// No description provided for @segMusicLinkInvalid.
  ///
  /// In en, this message translates to:
  /// **'Paste a link from youtube.com, music.youtube.com or youtu.be.'**
  String get segMusicLinkInvalid;

  /// No description provided for @segMusicShuffle.
  ///
  /// In en, this message translates to:
  /// **'Shuffle the tracks'**
  String get segMusicShuffle;

  /// No description provided for @segMusicCrossfade.
  ///
  /// In en, this message translates to:
  /// **'Crossfade between tracks (seconds)'**
  String get segMusicCrossfade;

  /// No description provided for @segCrossfadeError.
  ///
  /// In en, this message translates to:
  /// **'Enter a crossfade from 0 to 20 seconds.'**
  String get segCrossfadeError;

  /// No description provided for @segAllTracks.
  ///
  /// In en, this message translates to:
  /// **'Show all {count} tracks'**
  String segAllTracks(int count);

  /// No description provided for @segAllTracksTip.
  ///
  /// In en, this message translates to:
  /// **'Show all {count} tracks. Shows every track in the music list. The music does not change.'**
  String segAllTracksTip(int count);

  /// No description provided for @segFewerTracks.
  ///
  /// In en, this message translates to:
  /// **'Show fewer tracks'**
  String get segFewerTracks;

  /// No description provided for @segFewerTracksTip.
  ///
  /// In en, this message translates to:
  /// **'Show fewer tracks. Shows only the first 8 tracks of the list. The music does not change.'**
  String get segFewerTracksTip;

  /// No description provided for @segRemoveTracks.
  ///
  /// In en, this message translates to:
  /// **'Remove all tracks'**
  String get segRemoveTracks;

  /// No description provided for @segRemoveTracksTip.
  ///
  /// In en, this message translates to:
  /// **'Remove all tracks. Takes every track out of the music list. The files stay in the media library. Undo returns the tracks. Nothing is saved until you save the segment.'**
  String get segRemoveTracksTip;

  /// No description provided for @segTracksRemoved.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 track removed} other{{count} tracks removed}}'**
  String segTracksRemoved(int count);

  /// No description provided for @segRemoveTracksUndoTip.
  ///
  /// In en, this message translates to:
  /// **'Undo. Returns the removed tracks to the music list. Nothing is saved until you save the segment.'**
  String get segRemoveTracksUndoTip;

  /// No description provided for @segFirstCard.
  ///
  /// In en, this message translates to:
  /// **'The countdown continues when you change cards or loop the segment'**
  String get segFirstCard;

  /// No description provided for @segTimeMode.
  ///
  /// In en, this message translates to:
  /// **'Countdown mode'**
  String get segTimeMode;

  /// No description provided for @segFromDuration.
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get segFromDuration;

  /// No description provided for @segUntilClock.
  ///
  /// In en, this message translates to:
  /// **'Specific time'**
  String get segUntilClock;

  /// No description provided for @segEndClock.
  ///
  /// In en, this message translates to:
  /// **'End time today (hh:mm)'**
  String get segEndClock;

  /// No description provided for @segBoothNow.
  ///
  /// In en, this message translates to:
  /// **'It is now {time} at the booth'**
  String segBoothNow(String time);

  /// No description provided for @segClockError.
  ///
  /// In en, this message translates to:
  /// **'Enter a time from 00:00 to 23:59'**
  String get segClockError;

  /// No description provided for @segClockHelp.
  ///
  /// In en, this message translates to:
  /// **'Uses the booth clock today. If the time has passed, the countdown ends immediately.'**
  String get segClockHelp;

  /// No description provided for @segAtZero.
  ///
  /// In en, this message translates to:
  /// **'At zero'**
  String get segAtZero;

  /// No description provided for @segAtZeroHide.
  ///
  /// In en, this message translates to:
  /// **'Hide countdown'**
  String get segAtZeroHide;

  /// No description provided for @segAtZeroLabel.
  ///
  /// In en, this message translates to:
  /// **'Show message'**
  String get segAtZeroLabel;

  /// No description provided for @segFinishText.
  ///
  /// In en, this message translates to:
  /// **'End message'**
  String get segFinishText;

  /// No description provided for @segFinishExample.
  ///
  /// In en, this message translates to:
  /// **'The service will start shortly'**
  String get segFinishExample;

  /// No description provided for @segReviewEnd.
  ///
  /// In en, this message translates to:
  /// **'Preview end message'**
  String get segReviewEnd;

  /// No description provided for @segReviewTime.
  ///
  /// In en, this message translates to:
  /// **'Preview countdown'**
  String get segReviewTime;

  /// No description provided for @segTimerDone.
  ///
  /// In en, this message translates to:
  /// **'Time is up'**
  String get segTimerDone;

  /// No description provided for @segTimerEndHint.
  ///
  /// In en, this message translates to:
  /// **'The cards continue to play'**
  String get segTimerEndHint;

  /// No description provided for @segClockRecheck.
  ///
  /// In en, this message translates to:
  /// **'Use the booth clock again'**
  String get segClockRecheck;

  /// No description provided for @segMusicOnCard.
  ///
  /// In en, this message translates to:
  /// **'Music on this card'**
  String get segMusicOnCard;

  /// No description provided for @segFollowAudio.
  ///
  /// In en, this message translates to:
  /// **'Pause for video sound'**
  String get segFollowAudio;

  /// No description provided for @segFollowPicture.
  ///
  /// In en, this message translates to:
  /// **'Follow segment music'**
  String get segFollowPicture;

  /// No description provided for @segKeepMusic.
  ///
  /// In en, this message translates to:
  /// **'Continue music'**
  String get segKeepMusic;

  /// No description provided for @segPauseMusic.
  ///
  /// In en, this message translates to:
  /// **'Pause music on this card'**
  String get segPauseMusic;

  /// No description provided for @segMixWarning.
  ///
  /// In en, this message translates to:
  /// **'Music and video audio play together'**
  String get segMixWarning;

  /// No description provided for @segPictureBackground.
  ///
  /// In en, this message translates to:
  /// **'Use segment background'**
  String get segPictureBackground;

  /// No description provided for @segChooseBackground.
  ///
  /// In en, this message translates to:
  /// **'Select image or video'**
  String get segChooseBackground;

  /// No description provided for @segBackgroundHelp.
  ///
  /// In en, this message translates to:
  /// **'Videos repeat silently. Cards can use their own backgrounds.'**
  String get segBackgroundHelp;

  /// No description provided for @segHideBackground.
  ///
  /// In en, this message translates to:
  /// **'Hide segment background'**
  String get segHideBackground;

  /// No description provided for @segShowBackground.
  ///
  /// In en, this message translates to:
  /// **'Show segment background'**
  String get segShowBackground;

  /// No description provided for @segTracks.
  ///
  /// In en, this message translates to:
  /// **'Audio tracks'**
  String get segTracks;

  /// No description provided for @segBackgroundOnly.
  ///
  /// In en, this message translates to:
  /// **'Preview background only'**
  String get segBackgroundOnly;

  /// No description provided for @segOutputBackground.
  ///
  /// In en, this message translates to:
  /// **'This preset shows only the background. Use Choose screens to add this layer.'**
  String get segOutputBackground;

  /// No description provided for @segOutputExcluded.
  ///
  /// In en, this message translates to:
  /// **'To show this layer, select this screen under Output screen'**
  String get segOutputExcluded;

  /// No description provided for @segFindFile.
  ///
  /// In en, this message translates to:
  /// **'Search files or folders'**
  String get segFindFile;

  /// No description provided for @segFileNoMatch.
  ///
  /// In en, this message translates to:
  /// **'No matching files'**
  String get segFileNoMatch;

  /// No description provided for @segNoTimerToday.
  ///
  /// In en, this message translates to:
  /// **'This time has passed. The countdown will end immediately.'**
  String get segNoTimerToday;

  /// No description provided for @segNotSaved.
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get segNotSaved;

  /// No description provided for @segDiscard.
  ///
  /// In en, this message translates to:
  /// **'Discard changes'**
  String get segDiscard;

  /// No description provided for @segDiscardPrompt.
  ///
  /// In en, this message translates to:
  /// **'Discard segment changes?'**
  String get segDiscardPrompt;

  /// No description provided for @rdBlank.
  ///
  /// In en, this message translates to:
  /// **'Start empty'**
  String get rdBlank;

  /// No description provided for @rdStarterWorship.
  ///
  /// In en, this message translates to:
  /// **'Sunday service'**
  String get rdStarterWorship;

  /// No description provided for @rdStarterPrayer.
  ///
  /// In en, this message translates to:
  /// **'Prayer meeting'**
  String get rdStarterPrayer;

  /// No description provided for @rdStarterChristmas.
  ///
  /// In en, this message translates to:
  /// **'Christmas service'**
  String get rdStarterChristmas;

  /// No description provided for @rdStarterTalk.
  ///
  /// In en, this message translates to:
  /// **'Seminar'**
  String get rdStarterTalk;

  /// No description provided for @rdStarterLabel.
  ///
  /// In en, this message translates to:
  /// **'Outline · {name}'**
  String rdStarterLabel(String name);

  /// No description provided for @rdStarterHint.
  ///
  /// In en, this message translates to:
  /// **'Add your songs and files after you create the rundown'**
  String get rdStarterHint;

  /// No description provided for @rdStarterHintTemplate.
  ///
  /// In en, this message translates to:
  /// **'You can reuse these segments for future services'**
  String get rdStarterHintTemplate;

  /// No description provided for @rdAutoHint.
  ///
  /// In en, this message translates to:
  /// **'Announcement slides advance and loop. Change the timing in “Music, background & countdown”.'**
  String get rdAutoHint;

  /// No description provided for @rdWelcome.
  ///
  /// In en, this message translates to:
  /// **'Welcome'**
  String get rdWelcome;

  /// No description provided for @rdPraise.
  ///
  /// In en, this message translates to:
  /// **'Praise and worship'**
  String get rdPraise;

  /// No description provided for @rdReading.
  ///
  /// In en, this message translates to:
  /// **'Scripture reading'**
  String get rdReading;

  /// No description provided for @rdSermon.
  ///
  /// In en, this message translates to:
  /// **'Sermon'**
  String get rdSermon;

  /// No description provided for @rdResponse.
  ///
  /// In en, this message translates to:
  /// **'Response and offering'**
  String get rdResponse;

  /// No description provided for @rdSending.
  ///
  /// In en, this message translates to:
  /// **'Blessing'**
  String get rdSending;

  /// No description provided for @rdClosing.
  ///
  /// In en, this message translates to:
  /// **'Closing'**
  String get rdClosing;

  /// No description provided for @rdAnnouncements.
  ///
  /// In en, this message translates to:
  /// **'Announcements'**
  String get rdAnnouncements;

  /// No description provided for @rdPrayer.
  ///
  /// In en, this message translates to:
  /// **'Prayer'**
  String get rdPrayer;

  /// No description provided for @rdReflection.
  ///
  /// In en, this message translates to:
  /// **'Reflection'**
  String get rdReflection;

  /// No description provided for @rdCarol.
  ///
  /// In en, this message translates to:
  /// **'Christmas songs'**
  String get rdCarol;

  /// No description provided for @rdTalk.
  ///
  /// In en, this message translates to:
  /// **'Presentation'**
  String get rdTalk;

  /// No description provided for @rdDiscussion.
  ///
  /// In en, this message translates to:
  /// **'Questions and answers'**
  String get rdDiscussion;

  /// No description provided for @rdSource.
  ///
  /// In en, this message translates to:
  /// **'Start with'**
  String get rdSource;

  /// No description provided for @rdFirst.
  ///
  /// In en, this message translates to:
  /// **'First segment'**
  String get rdFirst;

  /// No description provided for @rdFirstHint.
  ///
  /// In en, this message translates to:
  /// **'Announcements'**
  String get rdFirstHint;

  /// No description provided for @rdName.
  ///
  /// In en, this message translates to:
  /// **'Service name'**
  String get rdName;

  /// No description provided for @rdNameHint.
  ///
  /// In en, this message translates to:
  /// **'Sunday service'**
  String get rdNameHint;

  /// No description provided for @rdTemplateName.
  ///
  /// In en, this message translates to:
  /// **'Template name'**
  String get rdTemplateName;

  /// No description provided for @rdTemplateSource.
  ///
  /// In en, this message translates to:
  /// **'Copy segments from'**
  String get rdTemplateSource;

  /// No description provided for @rdTemplateTip.
  ///
  /// In en, this message translates to:
  /// **'Copies cards and segment settings'**
  String get rdTemplateTip;

  /// No description provided for @rdDate.
  ///
  /// In en, this message translates to:
  /// **'Date (dd/mm/yyyy)'**
  String get rdDate;

  /// No description provided for @rdDateError.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid day, month, and year.'**
  String get rdDateError;

  /// No description provided for @rdDayBack.
  ///
  /// In en, this message translates to:
  /// **'Previous day'**
  String get rdDayBack;

  /// No description provided for @rdDayNext.
  ///
  /// In en, this message translates to:
  /// **'Next day'**
  String get rdDayNext;

  /// No description provided for @rdSchedule.
  ///
  /// In en, this message translates to:
  /// **'Service times (optional)'**
  String get rdSchedule;

  /// No description provided for @editSaveUnconfirmed.
  ///
  /// In en, this message translates to:
  /// **'The booth has not confirmed the save. Check the rundown before you try again.'**
  String get editSaveUnconfirmed;

  /// No description provided for @editSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Not saved. Check the drive on the booth computer. Then try again.'**
  String get editSaveFailed;

  /// No description provided for @rdOffline.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to save. Your draft is still here.'**
  String get rdOffline;

  /// No description provided for @rdClockFormat.
  ///
  /// In en, this message translates to:
  /// **'hh:mm'**
  String get rdClockFormat;

  /// No description provided for @rdStarts.
  ///
  /// In en, this message translates to:
  /// **'Start time'**
  String get rdStarts;

  /// No description provided for @rdEnds.
  ///
  /// In en, this message translates to:
  /// **'End time'**
  String get rdEnds;

  /// No description provided for @rdStartTip.
  ///
  /// In en, this message translates to:
  /// **'A countdown can follow the service start time'**
  String get rdStartTip;

  /// No description provided for @rdCreate.
  ///
  /// In en, this message translates to:
  /// **'Create rundown'**
  String get rdCreate;

  /// No description provided for @rdTemplateCreate.
  ///
  /// In en, this message translates to:
  /// **'Create template'**
  String get rdTemplateCreate;

  /// No description provided for @rdDetails.
  ///
  /// In en, this message translates to:
  /// **'Service details'**
  String get rdDetails;

  /// No description provided for @rdTemplateEdit.
  ///
  /// In en, this message translates to:
  /// **'Template details'**
  String get rdTemplateEdit;

  /// No description provided for @rdSave.
  ///
  /// In en, this message translates to:
  /// **'Save changes'**
  String get rdSave;

  /// No description provided for @rdStale.
  ///
  /// In en, this message translates to:
  /// **'Details changed. Reopen this form.'**
  String get rdStale;

  /// No description provided for @rdSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved {name}'**
  String rdSaved(String name);

  /// No description provided for @rdSame.
  ///
  /// In en, this message translates to:
  /// **'A rundown already uses this name and date. Change one of them.'**
  String get rdSame;

  /// No description provided for @rdSameTemplate.
  ///
  /// In en, this message translates to:
  /// **'Template name in use. Choose another name.'**
  String get rdSameTemplate;

  /// No description provided for @rdBothChanged.
  ///
  /// In en, this message translates to:
  /// **'{field} changed. Which value should stay?'**
  String rdBothChanged(String field);

  /// No description provided for @rdUseLatest.
  ///
  /// In en, this message translates to:
  /// **'Use saved value'**
  String get rdUseLatest;

  /// No description provided for @rdUseDraft.
  ///
  /// In en, this message translates to:
  /// **'Keep my draft'**
  String get rdUseDraft;

  /// No description provided for @rdDurationGone.
  ///
  /// In en, this message translates to:
  /// **'You cannot set “{name}” to {duration}. The card was removed or locked.'**
  String rdDurationGone(String name, String duration);

  /// No description provided for @rdSkipDuration.
  ///
  /// In en, this message translates to:
  /// **'Discard this duration'**
  String get rdSkipDuration;

  /// No description provided for @rdOpenLive.
  ///
  /// In en, this message translates to:
  /// **'Open in Live'**
  String get rdOpenLive;

  /// No description provided for @rdOpenSafe.
  ///
  /// In en, this message translates to:
  /// **'Opening this rundown keeps the screens unchanged. Press Space when you are ready to start.'**
  String get rdOpenSafe;

  /// No description provided for @rdNoCards.
  ///
  /// In en, this message translates to:
  /// **'Add a card in Edit before you start'**
  String get rdNoCards;

  /// No description provided for @rdNeedsContent.
  ///
  /// In en, this message translates to:
  /// **'Add content to the card before you start'**
  String get rdNeedsContent;

  /// No description provided for @rdOpenCard.
  ///
  /// In en, this message translates to:
  /// **'Open card'**
  String get rdOpenCard;

  /// No description provided for @rdInEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit rundown'**
  String get rdInEdit;

  /// No description provided for @rdFresh.
  ///
  /// In en, this message translates to:
  /// **'Prepare your first service'**
  String get rdFresh;

  /// No description provided for @rdEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Add a song, text, image or video in Edit'**
  String get rdEmptyHint;

  /// No description provided for @rdStartNew.
  ///
  /// In en, this message translates to:
  /// **'Select Add rundown to begin'**
  String get rdStartNew;

  /// No description provided for @rdNoSongs.
  ///
  /// In en, this message translates to:
  /// **'No songs yet'**
  String get rdNoSongs;

  /// No description provided for @rdNoDecks.
  ///
  /// In en, this message translates to:
  /// **'No presentations yet'**
  String get rdNoDecks;

  /// No description provided for @rdNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No results. Try fewer words.'**
  String get rdNoMatches;

  /// No description provided for @rdChooseKind.
  ///
  /// In en, this message translates to:
  /// **'Content type'**
  String get rdChooseKind;

  /// No description provided for @rdEditHint.
  ///
  /// In en, this message translates to:
  /// **'Changes are saved here. Open this rundown in Live when you are ready.'**
  String get rdEditHint;

  /// No description provided for @rdOpenHint.
  ///
  /// In en, this message translates to:
  /// **'Open in Live without sending a slide'**
  String get rdOpenHint;

  /// No description provided for @rdReady.
  ///
  /// In en, this message translates to:
  /// **'Ready to start'**
  String get rdReady;

  /// No description provided for @rdDateLabel.
  ///
  /// In en, this message translates to:
  /// **'Start at {time}'**
  String rdDateLabel(String time);

  /// No description provided for @rdPickRundown.
  ///
  /// In en, this message translates to:
  /// **'Choose a rundown'**
  String get rdPickRundown;

  /// No description provided for @segPausedOnCard.
  ///
  /// In en, this message translates to:
  /// **'Music paused on this card'**
  String get segPausedOnCard;

  /// No description provided for @segTimedTarget.
  ///
  /// In en, this message translates to:
  /// **'When the time runs out, “{name}” goes on air'**
  String segTimedTarget(String name);

  /// No description provided for @layoutOpen.
  ///
  /// In en, this message translates to:
  /// **'Edit this card’s layout'**
  String get layoutOpen;

  /// No description provided for @layoutEditCard.
  ///
  /// In en, this message translates to:
  /// **'Edit layout'**
  String get layoutEditCard;

  /// No description provided for @layoutLoadingPresets.
  ///
  /// In en, this message translates to:
  /// **'Loading display presets…'**
  String get layoutLoadingPresets;

  /// No description provided for @layoutPresetsFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load display presets.'**
  String get layoutPresetsFailed;

  /// No description provided for @layoutLoadPresets.
  ///
  /// In en, this message translates to:
  /// **'Reload display presets'**
  String get layoutLoadPresets;

  /// No description provided for @layoutOnly.
  ///
  /// In en, this message translates to:
  /// **'Only this card changes. The preset stays the same.'**
  String get layoutOnly;

  /// No description provided for @layoutSongScope.
  ///
  /// In en, this message translates to:
  /// **'This card has {count} slides. The preset stays the same.'**
  String layoutSongScope(int count);

  /// No description provided for @layoutSongLive.
  ///
  /// In en, this message translates to:
  /// **'This card has {count} slides. After saving, select the live slide again or advance.'**
  String layoutSongLive(int count);

  /// No description provided for @layoutCardLive.
  ///
  /// In en, this message translates to:
  /// **'This card is live. After saving, select this slide again or go to another slide.'**
  String get layoutCardLive;

  /// No description provided for @layoutMediaLive.
  ///
  /// In en, this message translates to:
  /// **'This card is live. After saving, select the card again in Live.'**
  String get layoutMediaLive;

  /// No description provided for @layoutSave.
  ///
  /// In en, this message translates to:
  /// **'Save to card'**
  String get layoutSave;

  /// No description provided for @layoutUseDefault.
  ///
  /// In en, this message translates to:
  /// **'Automatic by content type'**
  String get layoutUseDefault;

  /// No description provided for @layoutFailed.
  ///
  /// In en, this message translates to:
  /// **'Approximate preview · Booth image unavailable'**
  String get layoutFailed;

  /// No description provided for @layoutMissing.
  ///
  /// In en, this message translates to:
  /// **'The booth cannot read one of the files.'**
  String get layoutMissing;

  /// No description provided for @layoutTextLarge.
  ///
  /// In en, this message translates to:
  /// **'Text needs more space. Widen the box, split the slide or reduce the size.'**
  String get layoutTextLarge;

  /// No description provided for @layoutFontMissing.
  ///
  /// In en, this message translates to:
  /// **'{font} is unavailable. The screen uses a substitute.'**
  String layoutFontMissing(String font);

  /// No description provided for @layoutCurrent.
  ///
  /// In en, this message translates to:
  /// **'Slide breaks are locked until another card is on air.'**
  String get layoutCurrent;

  /// No description provided for @layoutStale.
  ///
  /// In en, this message translates to:
  /// **'This card has changed. Close the editor and open the card again.'**
  String get layoutStale;

  /// No description provided for @layoutLayers.
  ///
  /// In en, this message translates to:
  /// **'Layers and visibility'**
  String get layoutLayers;

  /// No description provided for @layoutPosition.
  ///
  /// In en, this message translates to:
  /// **'Position and size'**
  String get layoutPosition;

  /// No description provided for @layoutCoordinates.
  ///
  /// In en, this message translates to:
  /// **'Layout pixels · {width} × {height}'**
  String layoutCoordinates(int width, int height);

  /// No description provided for @layoutEffects.
  ///
  /// In en, this message translates to:
  /// **'Text effects'**
  String get layoutEffects;

  /// No description provided for @layoutOptions.
  ///
  /// In en, this message translates to:
  /// **'Preset options'**
  String get layoutOptions;

  /// No description provided for @layoutPickFont.
  ///
  /// In en, this message translates to:
  /// **'Search fonts'**
  String get layoutPickFont;

  /// No description provided for @layoutNoFonts.
  ///
  /// In en, this message translates to:
  /// **'No matching fonts'**
  String get layoutNoFonts;

  /// No description provided for @layoutWeight.
  ///
  /// In en, this message translates to:
  /// **'Bold'**
  String get layoutWeight;

  /// No description provided for @layoutItalic.
  ///
  /// In en, this message translates to:
  /// **'Italic'**
  String get layoutItalic;

  /// No description provided for @layoutDivider.
  ///
  /// In en, this message translates to:
  /// **'Slide breaks'**
  String get layoutDivider;

  /// No description provided for @layoutFirstWords.
  ///
  /// In en, this message translates to:
  /// **'Start of slide {slide}'**
  String layoutFirstWords(int slide);

  /// No description provided for @layoutBreakHint.
  ///
  /// In en, this message translates to:
  /// **'Choose the first word of the next slide. The arrows move one word.'**
  String get layoutBreakHint;

  /// No description provided for @layoutSearchWord.
  ///
  /// In en, this message translates to:
  /// **'Find a starting word'**
  String get layoutSearchWord;

  /// No description provided for @layoutPreviewFont.
  ///
  /// In en, this message translates to:
  /// **'Font preview · {font}'**
  String layoutPreviewFont(String font);

  /// No description provided for @layoutDivide.
  ///
  /// In en, this message translates to:
  /// **'Split verse'**
  String get layoutDivide;

  /// No description provided for @layoutMoreHere.
  ///
  /// In en, this message translates to:
  /// **'Move one word to this slide'**
  String get layoutMoreHere;

  /// No description provided for @layoutLessHere.
  ///
  /// In en, this message translates to:
  /// **'Move one word to the next slide'**
  String get layoutLessHere;

  /// No description provided for @layoutReference.
  ///
  /// In en, this message translates to:
  /// **'Each slide keeps the verse reference'**
  String get layoutReference;

  /// No description provided for @layoutBack.
  ///
  /// In en, this message translates to:
  /// **'Back to card'**
  String get layoutBack;

  /// No description provided for @layoutBackLyrics.
  ///
  /// In en, this message translates to:
  /// **'Back to lyrics'**
  String get layoutBackLyrics;

  /// No description provided for @layoutBackLyricDraft.
  ///
  /// In en, this message translates to:
  /// **'Back to lyric draft'**
  String get layoutBackLyricDraft;

  /// No description provided for @layoutBackSlides.
  ///
  /// In en, this message translates to:
  /// **'Back to slides'**
  String get layoutBackSlides;

  /// No description provided for @layoutReset.
  ///
  /// In en, this message translates to:
  /// **'Use the original text boxes'**
  String get layoutReset;

  /// No description provided for @layoutRefresh.
  ///
  /// In en, this message translates to:
  /// **'Retry preview'**
  String get layoutRefresh;

  /// No description provided for @layoutExample.
  ///
  /// In en, this message translates to:
  /// **'Example slide'**
  String get layoutExample;

  /// No description provided for @layoutExampleSong.
  ///
  /// In en, this message translates to:
  /// **'Let all the earth sing'**
  String get layoutExampleSong;

  /// No description provided for @layoutDiscard.
  ///
  /// In en, this message translates to:
  /// **'Discard the layout changes?'**
  String get layoutDiscard;

  /// No description provided for @layoutMyCard.
  ///
  /// In en, this message translates to:
  /// **'This card’s display'**
  String get layoutMyCard;

  /// No description provided for @layoutShowSaved.
  ///
  /// In en, this message translates to:
  /// **'Show saved layout'**
  String get layoutShowSaved;

  /// No description provided for @layoutRedo.
  ///
  /// In en, this message translates to:
  /// **'Redo'**
  String get layoutRedo;

  /// No description provided for @layoutKeep.
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get layoutKeep;

  /// No description provided for @layoutBackToRundown.
  ///
  /// In en, this message translates to:
  /// **'Back to rundown'**
  String get layoutBackToRundown;

  /// No description provided for @layoutNotesNow.
  ///
  /// In en, this message translates to:
  /// **'Current slide notes'**
  String get layoutNotesNow;

  /// No description provided for @layoutNotesNext.
  ///
  /// In en, this message translates to:
  /// **'Next slide notes'**
  String get layoutNotesNext;

  /// No description provided for @layoutSavedView.
  ///
  /// In en, this message translates to:
  /// **'Saved layout'**
  String get layoutSavedView;

  /// No description provided for @layoutReturnDraft.
  ///
  /// In en, this message translates to:
  /// **'Show changes'**
  String get layoutReturnDraft;

  /// No description provided for @layoutAppearance.
  ///
  /// In en, this message translates to:
  /// **'Background and transitions'**
  String get layoutAppearance;

  /// No description provided for @layoutMoveText.
  ///
  /// In en, this message translates to:
  /// **'Move “{word}” to slide {slide}'**
  String layoutMoveText(String word, int slide);

  /// No description provided for @layoutWaitSave.
  ///
  /// In en, this message translates to:
  /// **'Save changes to this card only'**
  String get layoutWaitSave;

  /// No description provided for @layoutPresetDiscard.
  ///
  /// In en, this message translates to:
  /// **'Discard unsaved preset changes?'**
  String get layoutPresetDiscard;

  /// No description provided for @layoutDefaultName.
  ///
  /// In en, this message translates to:
  /// **'Automatic · {name}'**
  String layoutDefaultName(String name);

  /// No description provided for @layoutPresetCopy.
  ///
  /// In en, this message translates to:
  /// **'Duplicate preset'**
  String get layoutPresetCopy;

  /// No description provided for @layoutPresetApply.
  ///
  /// In en, this message translates to:
  /// **'Save preset'**
  String get layoutPresetApply;

  /// No description provided for @layoutPresetName.
  ///
  /// In en, this message translates to:
  /// **'Preset name'**
  String get layoutPresetName;

  /// No description provided for @layoutPresetIntro.
  ///
  /// In en, this message translates to:
  /// **'Choose a preset to edit'**
  String get layoutPresetIntro;

  /// No description provided for @layoutEditPreset.
  ///
  /// In en, this message translates to:
  /// **'Edit preset “{name}”'**
  String layoutEditPreset(String name);

  /// No description provided for @layoutScope.
  ///
  /// In en, this message translates to:
  /// **'Affects all cards that use {name}'**
  String layoutScope(String name);

  /// No description provided for @layoutSwitch.
  ///
  /// In en, this message translates to:
  /// **'Save or discard your changes first'**
  String get layoutSwitch;

  /// No description provided for @layoutPresetDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Create a copy'**
  String get layoutPresetDuplicate;

  /// No description provided for @layoutPresetDuplicateName.
  ///
  /// In en, this message translates to:
  /// **'Name for the copy'**
  String get layoutPresetDuplicateName;

  /// No description provided for @layoutEditName.
  ///
  /// In en, this message translates to:
  /// **'Rename preset'**
  String get layoutEditName;

  /// No description provided for @layoutNameLimit.
  ///
  /// In en, this message translates to:
  /// **'Use 1 to 64 characters'**
  String get layoutNameLimit;

  /// No description provided for @layoutPictureTitle.
  ///
  /// In en, this message translates to:
  /// **'Picture on {screen}'**
  String layoutPictureTitle(String screen);

  /// No description provided for @layoutCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy to {screen}'**
  String layoutCopy(String screen);

  /// No description provided for @layoutCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied the layout to {screen}'**
  String layoutCopied(String screen);

  /// No description provided for @layoutCopyExplain.
  ///
  /// In en, this message translates to:
  /// **'Replaces the layout and background. You can undo this.'**
  String get layoutCopyExplain;

  /// No description provided for @layoutResetOne.
  ///
  /// In en, this message translates to:
  /// **'Restore saved layout on {screen}'**
  String layoutResetOne(String screen);

  /// No description provided for @layoutCenterBox.
  ///
  /// In en, this message translates to:
  /// **'Center on screen'**
  String get layoutCenterBox;

  /// No description provided for @layoutFitWhole.
  ///
  /// In en, this message translates to:
  /// **'Show whole picture'**
  String get layoutFitWhole;

  /// No description provided for @layoutFillFrame.
  ///
  /// In en, this message translates to:
  /// **'Fill screen'**
  String get layoutFillFrame;

  /// No description provided for @layoutKeepRatio.
  ///
  /// In en, this message translates to:
  /// **'Keep proportions'**
  String get layoutKeepRatio;

  /// No description provided for @layoutUseContent.
  ///
  /// In en, this message translates to:
  /// **'Follow the card and segment'**
  String get layoutUseContent;

  /// No description provided for @layoutUseClear.
  ///
  /// In en, this message translates to:
  /// **'Transparent'**
  String get layoutUseClear;

  /// No description provided for @layoutUseSolid.
  ///
  /// In en, this message translates to:
  /// **'Solid color'**
  String get layoutUseSolid;

  /// No description provided for @layoutUseBlack.
  ///
  /// In en, this message translates to:
  /// **'Black'**
  String get layoutUseBlack;

  /// No description provided for @layoutResetFrame.
  ///
  /// In en, this message translates to:
  /// **'Use the card’s framing'**
  String get layoutResetFrame;

  /// No description provided for @layoutHidden.
  ///
  /// In en, this message translates to:
  /// **'Slide hidden on {screen}'**
  String layoutHidden(String screen);

  /// No description provided for @previewMask.
  ///
  /// In en, this message translates to:
  /// **'LED mask in preview'**
  String get previewMask;

  /// No description provided for @sharedBackdrop.
  ///
  /// In en, this message translates to:
  /// **'Shared background'**
  String get sharedBackdrop;

  /// No description provided for @speakerMonitor.
  ///
  /// In en, this message translates to:
  /// **'Speaker monitor'**
  String get speakerMonitor;

  /// No description provided for @speakerMonitorOn.
  ///
  /// In en, this message translates to:
  /// **'The current slide fills most of the screen. The next slide and Stage timer stay in view. Turn this off to restore your layout.'**
  String get speakerMonitorOn;

  /// No description provided for @speakerMonitorOff.
  ///
  /// In en, this message translates to:
  /// **'Turn this on for large slides and a Stage timer. Your layout stays saved.'**
  String get speakerMonitorOff;

  /// No description provided for @otherStageLayouts.
  ///
  /// In en, this message translates to:
  /// **'More layouts'**
  String get otherStageLayouts;

  /// No description provided for @layoutShowContent.
  ///
  /// In en, this message translates to:
  /// **'Show slide'**
  String get layoutShowContent;

  /// No description provided for @layoutMediaOn.
  ///
  /// In en, this message translates to:
  /// **'Picture size'**
  String get layoutMediaOn;

  /// No description provided for @layoutArtSearch.
  ///
  /// In en, this message translates to:
  /// **'Search photos and videos'**
  String get layoutArtSearch;

  /// No description provided for @layoutNoArt.
  ///
  /// In en, this message translates to:
  /// **'No matching file'**
  String get layoutNoArt;

  /// No description provided for @layoutFontForAll.
  ///
  /// In en, this message translates to:
  /// **'Use this font across this screen'**
  String get layoutFontForAll;

  /// No description provided for @layoutVisible.
  ///
  /// In en, this message translates to:
  /// **'Logos and graphics'**
  String get layoutVisible;

  /// No description provided for @layoutReplacePreset.
  ///
  /// In en, this message translates to:
  /// **'Replace this card’s layout?'**
  String get layoutReplacePreset;

  /// No description provided for @layoutReplaceWith.
  ///
  /// In en, this message translates to:
  /// **'Apply the “{name}” preset'**
  String layoutReplaceWith(String name);

  /// No description provided for @layoutRemovePreset.
  ///
  /// In en, this message translates to:
  /// **'Remove preset'**
  String get layoutRemovePreset;

  /// No description provided for @layoutBoxFull.
  ///
  /// In en, this message translates to:
  /// **'Full screen'**
  String get layoutBoxFull;

  /// No description provided for @layoutBoxLow.
  ///
  /// In en, this message translates to:
  /// **'Lower third'**
  String get layoutBoxLow;

  /// No description provided for @layoutBoxHigh.
  ///
  /// In en, this message translates to:
  /// **'Top banner'**
  String get layoutBoxHigh;

  /// No description provided for @layoutArrange.
  ///
  /// In en, this message translates to:
  /// **'Arrange text'**
  String get layoutArrange;

  /// No description provided for @layoutScreenBackdrop.
  ///
  /// In en, this message translates to:
  /// **'Background'**
  String get layoutScreenBackdrop;

  /// No description provided for @layoutKeepCard.
  ///
  /// In en, this message translates to:
  /// **'Keep the card layout'**
  String get layoutKeepCard;

  /// No description provided for @layoutPictureMarginsHint.
  ///
  /// In en, this message translates to:
  /// **'Set the guide distance from each edge as a percentage of the screen.'**
  String get layoutPictureMarginsHint;

  /// No description provided for @layoutMarginsHint.
  ///
  /// In en, this message translates to:
  /// **'Set each margin as a percentage of this screen. Text outside the guides can be cut off.'**
  String get layoutMarginsHint;

  /// No description provided for @layoutMinType.
  ///
  /// In en, this message translates to:
  /// **'Limit text shrinking'**
  String get layoutMinType;

  /// No description provided for @layoutMinPercent.
  ///
  /// In en, this message translates to:
  /// **'Minimum size'**
  String get layoutMinPercent;

  /// No description provided for @layoutMinHint.
  ///
  /// In en, this message translates to:
  /// **'Keep at least {n}% of the original font size'**
  String layoutMinHint(int n);

  /// No description provided for @layoutDefaultMargins.
  ///
  /// In en, this message translates to:
  /// **'Reset margins to 5%'**
  String get layoutDefaultMargins;

  /// No description provided for @layoutFitScreens.
  ///
  /// In en, this message translates to:
  /// **'Fit to all screens'**
  String get layoutFitScreens;

  /// No description provided for @layoutFitting.
  ///
  /// In en, this message translates to:
  /// **'Checking text on each screen…'**
  String get layoutFitting;

  /// No description provided for @layoutFitOne.
  ///
  /// In en, this message translates to:
  /// **'The verse fits on one slide'**
  String get layoutFitOne;

  /// No description provided for @layoutFitChange.
  ///
  /// In en, this message translates to:
  /// **'The verse fits on {n} slides. Check the breaks in the right panel.'**
  String layoutFitChange(int n);

  /// No description provided for @layoutFitManual.
  ///
  /// In en, this message translates to:
  /// **'Enlarge the text box on {screens}, then try again.'**
  String layoutFitManual(String screens);

  /// No description provided for @layoutFitFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not check the verse. Try again or choose the slide count.'**
  String get layoutFitFailed;

  /// No description provided for @layoutCopyTextStyle.
  ///
  /// In en, this message translates to:
  /// **'Copy text style'**
  String get layoutCopyTextStyle;

  /// No description provided for @layoutPasteTextStyle.
  ///
  /// In en, this message translates to:
  /// **'Paste text style'**
  String get layoutPasteTextStyle;

  /// No description provided for @layoutStyleStored.
  ///
  /// In en, this message translates to:
  /// **'Text style copied. Select another text box and choose Paste text style.'**
  String get layoutStyleStored;

  /// No description provided for @planFindFloor.
  ///
  /// In en, this message translates to:
  /// **'Text does not fit at {n}% on {screen}. Split the slide or enlarge the text box.'**
  String planFindFloor(int n, String screen);

  /// No description provided for @layoutCompareScreens.
  ///
  /// In en, this message translates to:
  /// **'Compare changes'**
  String get layoutCompareScreens;

  /// No description provided for @layoutEndCompare.
  ///
  /// In en, this message translates to:
  /// **'Close comparison'**
  String get layoutEndCompare;

  /// No description provided for @layoutPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous versions'**
  String get layoutPrevious;

  /// No description provided for @layoutEmptyHistory.
  ///
  /// In en, this message translates to:
  /// **'No earlier versions. Save a change to keep the previous version here.'**
  String get layoutEmptyHistory;

  /// No description provided for @layoutHistoryHint.
  ///
  /// In en, this message translates to:
  /// **'Check each screen. Open this version in the editor to restore it.'**
  String get layoutHistoryHint;

  /// No description provided for @layoutReadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load previous versions. Try again.'**
  String get layoutReadFailed;

  /// No description provided for @layoutVersionLabel.
  ///
  /// In en, this message translates to:
  /// **'Replaced {date}'**
  String layoutVersionLabel(String date);

  /// No description provided for @layoutVersionDraft.
  ///
  /// In en, this message translates to:
  /// **'Open in editor'**
  String get layoutVersionDraft;

  /// No description provided for @layoutRestored.
  ///
  /// In en, this message translates to:
  /// **'The earlier version is open in the editor. Save to use it.'**
  String get layoutRestored;

  /// No description provided for @layoutIncompatible.
  ///
  /// In en, this message translates to:
  /// **'The screens for this preset have changed. Close and reopen the editor.'**
  String get layoutIncompatible;

  /// No description provided for @layoutCopyOther.
  ///
  /// In en, this message translates to:
  /// **'Copy to another screen'**
  String get layoutCopyOther;

  /// No description provided for @layoutCardDwell.
  ///
  /// In en, this message translates to:
  /// **'Picture advance'**
  String get layoutCardDwell;

  /// No description provided for @layoutMediaTrim.
  ///
  /// In en, this message translates to:
  /// **'Edit playback'**
  String get layoutMediaTrim;

  /// No description provided for @layoutSourcePreview.
  ///
  /// In en, this message translates to:
  /// **'Original file'**
  String get layoutSourcePreview;

  /// No description provided for @outputPreviousSlide.
  ///
  /// In en, this message translates to:
  /// **'Previous slide'**
  String get outputPreviousSlide;

  /// No description provided for @outputNextSlide.
  ///
  /// In en, this message translates to:
  /// **'Next slide'**
  String get outputNextSlide;

  /// No description provided for @bibleAfterCard.
  ///
  /// In en, this message translates to:
  /// **'After “{card}”'**
  String bibleAfterCard(String card);

  /// No description provided for @bibleSearchExample.
  ///
  /// In en, this message translates to:
  /// **'Try “Yohanes 3:16” or “kasih”'**
  String get bibleSearchExample;

  /// No description provided for @bibleNoMatch.
  ///
  /// In en, this message translates to:
  /// **'No verses found. Check the reference or use fewer words.'**
  String get bibleNoMatch;

  /// No description provided for @biblePreviewHere.
  ///
  /// In en, this message translates to:
  /// **'Preview on {screen}'**
  String biblePreviewHere(String screen);

  /// No description provided for @bibleSearchMissing.
  ///
  /// In en, this message translates to:
  /// **'Select a rundown first'**
  String get bibleSearchMissing;

  /// No description provided for @biblePreviewReading.
  ///
  /// In en, this message translates to:
  /// **'Preparing slides…'**
  String get biblePreviewReading;

  /// No description provided for @bibleSeeResults.
  ///
  /// In en, this message translates to:
  /// **'Back to results'**
  String get bibleSeeResults;

  /// No description provided for @layoutPickTranslation.
  ///
  /// In en, this message translates to:
  /// **'Search translations'**
  String get layoutPickTranslation;

  /// No description provided for @layoutChooseSlide.
  ///
  /// In en, this message translates to:
  /// **'Choose a slide to preview'**
  String get layoutChooseSlide;

  /// No description provided for @layoutSlideSearch.
  ///
  /// In en, this message translates to:
  /// **'Search by number, section or text'**
  String get layoutSlideSearch;

  /// No description provided for @outputDestinations.
  ///
  /// In en, this message translates to:
  /// **'Output screens'**
  String get outputDestinations;

  /// No description provided for @outputRoom.
  ///
  /// In en, this message translates to:
  /// **'Audience'**
  String get outputRoom;

  /// No description provided for @outputStream.
  ///
  /// In en, this message translates to:
  /// **'Broadcast'**
  String get outputStream;

  /// No description provided for @outputAlpha.
  ///
  /// In en, this message translates to:
  /// **'Transparent output'**
  String get outputAlpha;

  /// No description provided for @outputStage.
  ///
  /// In en, this message translates to:
  /// **'Stage'**
  String get outputStage;

  /// No description provided for @outputLayers.
  ///
  /// In en, this message translates to:
  /// **'Elements'**
  String get outputLayers;

  /// No description provided for @outputAddLayer.
  ///
  /// In en, this message translates to:
  /// **'Add element'**
  String get outputAddLayer;

  /// No description provided for @outputLayerSettings.
  ///
  /// In en, this message translates to:
  /// **'Arrange {name}'**
  String outputLayerSettings(String name);

  /// No description provided for @outputHide.
  ///
  /// In en, this message translates to:
  /// **'Hide {name}'**
  String outputHide(String name);

  /// No description provided for @outputShow.
  ///
  /// In en, this message translates to:
  /// **'Show {name}'**
  String outputShow(String name);

  /// No description provided for @outputLock.
  ///
  /// In en, this message translates to:
  /// **'Lock position and size'**
  String get outputLock;

  /// No description provided for @outputUnlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock position and size'**
  String get outputUnlock;

  /// No description provided for @outputCopyLayer.
  ///
  /// In en, this message translates to:
  /// **'Duplicate element'**
  String get outputCopyLayer;

  /// No description provided for @outputDeleteLayer.
  ///
  /// In en, this message translates to:
  /// **'Delete element'**
  String get outputDeleteLayer;

  /// No description provided for @outputLayerHidden.
  ///
  /// In en, this message translates to:
  /// **'Element hidden on {screen}'**
  String outputLayerHidden(String screen);

  /// No description provided for @outputBackLayout.
  ///
  /// In en, this message translates to:
  /// **'Screen layout'**
  String get outputBackLayout;

  /// No description provided for @outputLayout.
  ///
  /// In en, this message translates to:
  /// **'Layout'**
  String get outputLayout;

  /// No description provided for @outputStageLayout.
  ///
  /// In en, this message translates to:
  /// **'Stage layout'**
  String get outputStageLayout;

  /// No description provided for @outputStageNotes.
  ///
  /// In en, this message translates to:
  /// **'Text & notes'**
  String get outputStageNotes;

  /// No description provided for @outputStagePair.
  ///
  /// In en, this message translates to:
  /// **'Now & next'**
  String get outputStagePair;

  /// No description provided for @outputStagePreview.
  ///
  /// In en, this message translates to:
  /// **'Slide previews'**
  String get outputStagePreview;

  /// No description provided for @outputStageTime.
  ///
  /// In en, this message translates to:
  /// **'Text & timers'**
  String get outputStageTime;

  /// No description provided for @outputStageMirror.
  ///
  /// In en, this message translates to:
  /// **'Audience view'**
  String get outputStageMirror;

  /// No description provided for @outputStageSong.
  ///
  /// In en, this message translates to:
  /// **'Song sections'**
  String get outputStageSong;

  /// No description provided for @outputStageSection.
  ///
  /// In en, this message translates to:
  /// **'Current song section'**
  String get outputStageSection;

  /// No description provided for @outputStageNextSection.
  ///
  /// In en, this message translates to:
  /// **'Next song section'**
  String get outputStageNextSection;

  /// No description provided for @outputStageTitle.
  ///
  /// In en, this message translates to:
  /// **'Card title'**
  String get outputStageTitle;

  /// No description provided for @outputTryClock.
  ///
  /// In en, this message translates to:
  /// **'Preview 15:00'**
  String get outputTryClock;

  /// No description provided for @outputClockExample.
  ///
  /// In en, this message translates to:
  /// **'15:00 example · Editor only'**
  String get outputClockExample;

  /// No description provided for @outputEnableClock.
  ///
  /// In en, this message translates to:
  /// **'To show the countdown during a service, turn it on in “Music, background & countdown”'**
  String get outputEnableClock;

  /// No description provided for @outputStageCountdown.
  ///
  /// In en, this message translates to:
  /// **'Segment countdown'**
  String get outputStageCountdown;

  /// No description provided for @outputStageVideoLeft.
  ///
  /// In en, this message translates to:
  /// **'Time left in video'**
  String get outputStageVideoLeft;

  /// No description provided for @outputStageContent.
  ///
  /// In en, this message translates to:
  /// **'Slides'**
  String get outputStageContent;

  /// No description provided for @outputStageCues.
  ///
  /// In en, this message translates to:
  /// **'Notes and cues'**
  String get outputStageCues;

  /// No description provided for @outputStageTimeList.
  ///
  /// In en, this message translates to:
  /// **'Clocks and timers'**
  String get outputStageTimeList;

  /// No description provided for @outputStageScreens.
  ///
  /// In en, this message translates to:
  /// **'Live screen feeds'**
  String get outputStageScreens;

  /// No description provided for @outputStageOn.
  ///
  /// In en, this message translates to:
  /// **'Only {screen} changes'**
  String outputStageOn(String screen);

  /// No description provided for @outputStageEmpty.
  ///
  /// In en, this message translates to:
  /// **'Choose a layout or add an element'**
  String get outputStageEmpty;

  /// No description provided for @outputOverlap.
  ///
  /// In en, this message translates to:
  /// **'This text box overlaps “{name}”. Move or resize it.'**
  String outputOverlap(String name);

  /// No description provided for @outputStageUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Empty until content is available'**
  String get outputStageUnavailable;

  /// No description provided for @outputDynamic.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get outputDynamic;

  /// No description provided for @outputDefaultSong.
  ///
  /// In en, this message translates to:
  /// **'Verse 1'**
  String get outputDefaultSong;

  /// No description provided for @outputDefaultChorus.
  ///
  /// In en, this message translates to:
  /// **'Chorus'**
  String get outputDefaultChorus;

  /// No description provided for @outputDefaultLine.
  ///
  /// In en, this message translates to:
  /// **'Let every voice sing together'**
  String get outputDefaultLine;

  /// No description provided for @outputExampleTitle.
  ///
  /// In en, this message translates to:
  /// **'Sunday service'**
  String get outputExampleTitle;

  /// No description provided for @outputExampleNotes.
  ///
  /// In en, this message translates to:
  /// **'Invite everyone to stand.'**
  String get outputExampleNotes;

  /// No description provided for @outputLocked.
  ///
  /// In en, this message translates to:
  /// **'Position and size locked'**
  String get outputLocked;

  /// No description provided for @editVerseLayout.
  ///
  /// In en, this message translates to:
  /// **'Verse layout'**
  String get editVerseLayout;

  /// No description provided for @outputSelectTip.
  ///
  /// In en, this message translates to:
  /// **'Drag to reorder. The top layer appears in front.'**
  String get outputSelectTip;

  /// No description provided for @outputMainText.
  ///
  /// In en, this message translates to:
  /// **'Slide text'**
  String get outputMainText;

  /// No description provided for @outputPicture.
  ///
  /// In en, this message translates to:
  /// **'Picture or video'**
  String get outputPicture;

  /// No description provided for @outputWidth.
  ///
  /// In en, this message translates to:
  /// **'Width'**
  String get outputWidth;

  /// No description provided for @outputHeight.
  ///
  /// In en, this message translates to:
  /// **'Height'**
  String get outputHeight;

  /// No description provided for @outputLeft.
  ///
  /// In en, this message translates to:
  /// **'From left'**
  String get outputLeft;

  /// No description provided for @outputTop.
  ///
  /// In en, this message translates to:
  /// **'From top'**
  String get outputTop;

  /// No description provided for @outputBackground.
  ///
  /// In en, this message translates to:
  /// **'Screen background'**
  String get outputBackground;

  /// No description provided for @outputContrast.
  ///
  /// In en, this message translates to:
  /// **'Text readability'**
  String get outputContrast;

  /// No description provided for @outputSafe.
  ///
  /// In en, this message translates to:
  /// **'Show safe margins'**
  String get outputSafe;

  /// No description provided for @outputHideSafe.
  ///
  /// In en, this message translates to:
  /// **'Hide safe margins'**
  String get outputHideSafe;

  /// No description provided for @outputUnconfirmed.
  ///
  /// In en, this message translates to:
  /// **'Save unconfirmed. Check the connection and retry with this draft.'**
  String get outputUnconfirmed;

  /// No description provided for @outputPresetConflict.
  ///
  /// In en, this message translates to:
  /// **'This preset changed elsewhere. Reopen it to see the changes.'**
  String get outputPresetConflict;

  /// No description provided for @outputResetScreen.
  ///
  /// In en, this message translates to:
  /// **'Restore saved layout'**
  String get outputResetScreen;

  /// No description provided for @outputLayoutReplace.
  ///
  /// In en, this message translates to:
  /// **'A new layout replaces the current one.'**
  String get outputLayoutReplace;

  /// No description provided for @outputRestoreSaved.
  ///
  /// In en, this message translates to:
  /// **'Review previous layout'**
  String get outputRestoreSaved;

  /// No description provided for @outputRestoredDraft.
  ///
  /// In en, this message translates to:
  /// **'Review the previous layout. Save the preset to restore it.'**
  String get outputRestoredDraft;

  /// No description provided for @outputLoadLatest.
  ///
  /// In en, this message translates to:
  /// **'Discard changes and reload'**
  String get outputLoadLatest;

  /// No description provided for @outputSaved.
  ///
  /// In en, this message translates to:
  /// **'Preset “{name}” saved'**
  String outputSaved(String name);

  /// No description provided for @outputOverview.
  ///
  /// In en, this message translates to:
  /// **'All screens'**
  String get outputOverview;

  /// No description provided for @outputOverviewHint.
  ///
  /// In en, this message translates to:
  /// **'Select a screen to edit. Live stays unchanged.'**
  String get outputOverviewHint;

  /// No description provided for @outputLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading preview…'**
  String get outputLoading;

  /// No description provided for @outputFontSubstitution.
  ///
  /// In en, this message translates to:
  /// **'Missing font · {font}'**
  String outputFontSubstitution(String font);

  /// No description provided for @outputHiddenSlide.
  ///
  /// In en, this message translates to:
  /// **'Slide hidden'**
  String get outputHiddenSlide;

  /// No description provided for @outputBackTo.
  ///
  /// In en, this message translates to:
  /// **'Back to {screen}'**
  String outputBackTo(String screen);

  /// No description provided for @outputShowProgram.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get outputShowProgram;

  /// No description provided for @outputBackToEditor.
  ///
  /// In en, this message translates to:
  /// **'Back to editor'**
  String get outputBackToEditor;

  /// No description provided for @graphicHide.
  ///
  /// In en, this message translates to:
  /// **'Hide this graphic'**
  String get graphicHide;

  /// No description provided for @outputCustomColour.
  ///
  /// In en, this message translates to:
  /// **'Custom color'**
  String get outputCustomColour;

  /// No description provided for @outputColourHelp.
  ///
  /// In en, this message translates to:
  /// **'Enter a color such as #224466'**
  String get outputColourHelp;

  /// No description provided for @outputHue.
  ///
  /// In en, this message translates to:
  /// **'Hue'**
  String get outputHue;

  /// No description provided for @outputSaturation.
  ///
  /// In en, this message translates to:
  /// **'Saturation'**
  String get outputSaturation;

  /// No description provided for @outputBrightness.
  ///
  /// In en, this message translates to:
  /// **'Brightness'**
  String get outputBrightness;

  /// No description provided for @outputShadow.
  ///
  /// In en, this message translates to:
  /// **'Text shadow'**
  String get outputShadow;

  /// No description provided for @outputShadowBlur.
  ///
  /// In en, this message translates to:
  /// **'Blur'**
  String get outputShadowBlur;

  /// No description provided for @outputShadowX.
  ///
  /// In en, this message translates to:
  /// **'Horizontal offset'**
  String get outputShadowX;

  /// No description provided for @outputShadowY.
  ///
  /// In en, this message translates to:
  /// **'Vertical offset'**
  String get outputShadowY;

  /// No description provided for @outputAssetGroup.
  ///
  /// In en, this message translates to:
  /// **'Pictures and shapes'**
  String get outputAssetGroup;

  /// No description provided for @outputChooseImage.
  ///
  /// In en, this message translates to:
  /// **'Select picture'**
  String get outputChooseImage;

  /// No description provided for @outputBrowseFile.
  ///
  /// In en, this message translates to:
  /// **'Select local file'**
  String get outputBrowseFile;

  /// No description provided for @outputFindImage.
  ///
  /// In en, this message translates to:
  /// **'Find a picture'**
  String get outputFindImage;

  /// No description provided for @outputEmptyImage.
  ///
  /// In en, this message translates to:
  /// **'No pictures in the media library'**
  String get outputEmptyImage;

  /// No description provided for @outputNoImageMatch.
  ///
  /// In en, this message translates to:
  /// **'No pictures match this search'**
  String get outputNoImageMatch;

  /// No description provided for @outputSelectToReplace.
  ///
  /// In en, this message translates to:
  /// **'Select replacement picture'**
  String get outputSelectToReplace;

  /// No description provided for @outputChooseBackdrop.
  ///
  /// In en, this message translates to:
  /// **'Choose a picture or video…'**
  String get outputChooseBackdrop;

  /// No description provided for @outputCommonSettings.
  ///
  /// In en, this message translates to:
  /// **'All outputs except Stage'**
  String get outputCommonSettings;

  /// No description provided for @outputShowProps.
  ///
  /// In en, this message translates to:
  /// **'Keep graphics on screen across slides'**
  String get outputShowProps;

  /// No description provided for @outputStagePictureHelp.
  ///
  /// In en, this message translates to:
  /// **'This picture stays on Stage while the preset is active'**
  String get outputStagePictureHelp;

  /// No description provided for @outputShapeFill.
  ///
  /// In en, this message translates to:
  /// **'Fill color'**
  String get outputShapeFill;

  /// No description provided for @outputMediaExample.
  ///
  /// In en, this message translates to:
  /// **'Preview a picture or video'**
  String get outputMediaExample;

  /// No description provided for @outputSampleCard.
  ///
  /// In en, this message translates to:
  /// **'Preview with a card'**
  String get outputSampleCard;

  /// No description provided for @outputSampleFromLibrary.
  ///
  /// In en, this message translates to:
  /// **'Find a card'**
  String get outputSampleFromLibrary;

  /// No description provided for @outputExampleOnly.
  ///
  /// In en, this message translates to:
  /// **'Editor preview only'**
  String get outputExampleOnly;

  /// No description provided for @outputUseSegmentLogo.
  ///
  /// In en, this message translates to:
  /// **'Allow segment logo'**
  String get outputUseSegmentLogo;

  /// No description provided for @outputUseSegmentCountdown.
  ///
  /// In en, this message translates to:
  /// **'Allow segment countdown'**
  String get outputUseSegmentCountdown;

  /// No description provided for @outputSegmentExplain.
  ///
  /// In en, this message translates to:
  /// **'Set up the logo and countdown in “Music, background & countdown”'**
  String get outputSegmentExplain;

  /// No description provided for @segExcludedByLayout.
  ///
  /// In en, this message translates to:
  /// **'The card layout hides this layer. Edit the layout to show it.'**
  String get segExcludedByLayout;

  /// No description provided for @segOverlayFont.
  ///
  /// In en, this message translates to:
  /// **'The booth does not have the countdown font. Select another font in Countdown, under Text style.'**
  String get segOverlayFont;

  /// No description provided for @outputPlace.
  ///
  /// In en, this message translates to:
  /// **'Position on screen'**
  String get outputPlace;

  /// No description provided for @placeTopLeft.
  ///
  /// In en, this message translates to:
  /// **'Move to top left'**
  String get placeTopLeft;

  /// No description provided for @placeTopCentre.
  ///
  /// In en, this message translates to:
  /// **'Move to top center'**
  String get placeTopCentre;

  /// No description provided for @placeTopRight.
  ///
  /// In en, this message translates to:
  /// **'Move to top right'**
  String get placeTopRight;

  /// No description provided for @placeMidLeft.
  ///
  /// In en, this message translates to:
  /// **'Move to center left'**
  String get placeMidLeft;

  /// No description provided for @placeMidRight.
  ///
  /// In en, this message translates to:
  /// **'Move to center right'**
  String get placeMidRight;

  /// No description provided for @placeBottomLeft.
  ///
  /// In en, this message translates to:
  /// **'Move to bottom left'**
  String get placeBottomLeft;

  /// No description provided for @placeBottomCentre.
  ///
  /// In en, this message translates to:
  /// **'Move to bottom center'**
  String get placeBottomCentre;

  /// No description provided for @placeBottomRight.
  ///
  /// In en, this message translates to:
  /// **'Move to bottom right'**
  String get placeBottomRight;

  /// No description provided for @clipDiscardPrompt.
  ///
  /// In en, this message translates to:
  /// **'Discard playback changes?'**
  String get clipDiscardPrompt;

  /// No description provided for @clipDiscardBody.
  ///
  /// In en, this message translates to:
  /// **'This card will keep its saved settings'**
  String get clipDiscardBody;

  /// No description provided for @practiceLesson.
  ///
  /// In en, this message translates to:
  /// **'Exercise'**
  String get practiceLesson;

  /// No description provided for @practiceAgain.
  ///
  /// In en, this message translates to:
  /// **'Restart this exercise'**
  String get practiceAgain;

  /// No description provided for @practiceNext.
  ///
  /// In en, this message translates to:
  /// **'Next exercise'**
  String get practiceNext;

  /// No description provided for @practiceSongs.
  ///
  /// In en, this message translates to:
  /// **'Start a song and repeat the chorus'**
  String get practiceSongs;

  /// No description provided for @practiceVerse.
  ///
  /// In en, this message translates to:
  /// **'Insert a Bible verse'**
  String get practiceVerse;

  /// No description provided for @practiceFile.
  ///
  /// In en, this message translates to:
  /// **'Find a missing image'**
  String get practiceFile;

  /// No description provided for @practiceLayout.
  ///
  /// In en, this message translates to:
  /// **'Center the lyrics'**
  String get practiceLayout;

  /// No description provided for @practiceRestart.
  ///
  /// In en, this message translates to:
  /// **'Start the second service'**
  String get practiceRestart;

  /// No description provided for @practiceVerseHint.
  ///
  /// In en, this message translates to:
  /// **'Search for Yohanes 11:35. Press Enter to add the verse.'**
  String get practiceVerseHint;

  /// No description provided for @practiceVerseReady.
  ///
  /// In en, this message translates to:
  /// **'The verse is next. Press Space to show it.'**
  String get practiceVerseReady;

  /// No description provided for @practiceVerseShown.
  ///
  /// In en, this message translates to:
  /// **'Yohanes 11:35 is on the practice screen'**
  String get practiceVerseShown;

  /// No description provided for @practiceFileHint.
  ///
  /// In en, this message translates to:
  /// **'Choose Find file to replace the missing image'**
  String get practiceFileHint;

  /// No description provided for @practiceFileUse.
  ///
  /// In en, this message translates to:
  /// **'Use Welcome.png'**
  String get practiceFileUse;

  /// No description provided for @practiceFileSample.
  ///
  /// In en, this message translates to:
  /// **'This file is in the practice folder. Only this card will change.'**
  String get practiceFileSample;

  /// No description provided for @practiceFileDone.
  ///
  /// In en, this message translates to:
  /// **'The sample image is ready. The rundown passed the check.'**
  String get practiceFileDone;

  /// No description provided for @practiceLayoutHint.
  ///
  /// In en, this message translates to:
  /// **'Drag the lyrics to the center or choose Position on screen'**
  String get practiceLayoutHint;

  /// No description provided for @practiceLayoutReady.
  ///
  /// In en, this message translates to:
  /// **'Choose Apply to save the new position'**
  String get practiceLayoutReady;

  /// No description provided for @practiceLayoutDone.
  ///
  /// In en, this message translates to:
  /// **'The lyrics are centered on the practice screen'**
  String get practiceLayoutDone;

  /// No description provided for @practiceRestartHint.
  ///
  /// In en, this message translates to:
  /// **'Clear the screens with F1'**
  String get practiceRestartHint;

  /// No description provided for @practiceResetHint.
  ///
  /// In en, this message translates to:
  /// **'Choose Start again to reset the rundown'**
  String get practiceResetHint;

  /// No description provided for @practiceResetReady.
  ///
  /// In en, this message translates to:
  /// **'The first song is ready. Press Space to start the second service.'**
  String get practiceResetReady;

  /// No description provided for @practiceRestartDone.
  ///
  /// In en, this message translates to:
  /// **'The second service started on the first slide'**
  String get practiceRestartDone;

  /// No description provided for @practiceBoothLive.
  ///
  /// In en, this message translates to:
  /// **'The booth is live. Practice has stopped.'**
  String get practiceBoothLive;

  /// No description provided for @practiceSearchHelp.
  ///
  /// In en, this message translates to:
  /// **'The practice search contains Yohanes 11:35'**
  String get practiceSearchHelp;

  /// No description provided for @practiceDisplay.
  ///
  /// In en, this message translates to:
  /// **'Practice screen'**
  String get practiceDisplay;

  /// No description provided for @practiceClosing.
  ///
  /// In en, this message translates to:
  /// **'Closing song'**
  String get practiceClosing;

  /// No description provided for @practiceOpening.
  ///
  /// In en, this message translates to:
  /// **'Opening song'**
  String get practiceOpening;

  /// No description provided for @practiceStage.
  ///
  /// In en, this message translates to:
  /// **'Follow this step'**
  String get practiceStage;

  /// No description provided for @rdNextDay.
  ///
  /// In en, this message translates to:
  /// **'The end time is on the following day. Check both times before you save.'**
  String get rdNextDay;

  /// No description provided for @rdDuration.
  ///
  /// In en, this message translates to:
  /// **'Service length · {length}'**
  String rdDuration(String length);

  /// No description provided for @rdHours.
  ///
  /// In en, this message translates to:
  /// **'{value} h'**
  String rdHours(String value);

  /// No description provided for @rdMinutes.
  ///
  /// In en, this message translates to:
  /// **'{value} min'**
  String rdMinutes(String value);

  /// No description provided for @segServiceStart.
  ///
  /// In en, this message translates to:
  /// **'Follow the service start time'**
  String get segServiceStart;

  /// No description provided for @segServiceClock.
  ///
  /// In en, this message translates to:
  /// **'Service start (hh:mm)'**
  String get segServiceClock;

  /// No description provided for @segServiceHelp.
  ///
  /// In en, this message translates to:
  /// **'If the service time changes, this countdown follows it'**
  String get segServiceHelp;

  /// No description provided for @segServiceUpdate.
  ///
  /// In en, this message translates to:
  /// **'Saving also changes the start time for this service'**
  String get segServiceUpdate;

  /// No description provided for @segTemplateClock.
  ///
  /// In en, this message translates to:
  /// **'Each service uses its own start time. The preview uses a sample duration.'**
  String get segTemplateClock;

  /// No description provided for @segClockNeeded.
  ///
  /// In en, this message translates to:
  /// **'Set the service start time to show this countdown'**
  String get segClockNeeded;

  /// No description provided for @segClockMissing.
  ///
  /// In en, this message translates to:
  /// **'Start time missing'**
  String get segClockMissing;

  /// No description provided for @rdUnscheduled.
  ///
  /// In en, this message translates to:
  /// **'Scheduled countdowns stay off until you set the start time'**
  String get rdUnscheduled;

  /// No description provided for @segClockChanged.
  ///
  /// In en, this message translates to:
  /// **'The service start time changed. Open “Music, background & countdown” again to see the new time.'**
  String get segClockChanged;

  /// No description provided for @healthOutputVideo.
  ///
  /// In en, this message translates to:
  /// **'Video can stutter on {name}'**
  String healthOutputVideo(String name);

  /// No description provided for @healthOutputVideoEffect.
  ///
  /// In en, this message translates to:
  /// **'myPresenter missed up to {percent}% of the frames per screen in the last 20 seconds.'**
  String healthOutputVideoEffect(String percent);

  /// No description provided for @healthOutputVideoSteps.
  ///
  /// In en, this message translates to:
  /// **'Check the picture at the receiver.\nClose apps that the service does not use.\nCheck again after 20 seconds.'**
  String get healthOutputVideoSteps;

  /// No description provided for @healthOutputVideoHint.
  ///
  /// In en, this message translates to:
  /// **'Video can stutter. Open Readiness for details.'**
  String get healthOutputVideoHint;

  /// No description provided for @receiverVideoLoss.
  ///
  /// In en, this message translates to:
  /// **'Skipped frames · {percent}%'**
  String receiverVideoLoss(String percent);

  /// No description provided for @healthOutputGap.
  ///
  /// In en, this message translates to:
  /// **'Audio interrupted on {name}'**
  String healthOutputGap(String name);

  /// No description provided for @healthOutputGapEffect.
  ///
  /// In en, this message translates to:
  /// **'The sender skipped up to {ms} ms of audio.'**
  String healthOutputGapEffect(String ms);

  /// No description provided for @healthOutputGapSteps.
  ///
  /// In en, this message translates to:
  /// **'Check the sound at the receiver.\nIf the sound cuts out again, close apps that the service does not use.\nThis warning clears after 1 minute without another interruption.'**
  String get healthOutputGapSteps;

  /// No description provided for @healthOutputGapHint.
  ///
  /// In en, this message translates to:
  /// **'Audio interrupted. Open Readiness for details.'**
  String get healthOutputGapHint;

  /// No description provided for @receiverPanel.
  ///
  /// In en, this message translates to:
  /// **'Screen receivers'**
  String get receiverPanel;

  /// No description provided for @receiverCheck.
  ///
  /// In en, this message translates to:
  /// **'Check the receiver for {name}'**
  String receiverCheck(String name);

  /// No description provided for @receiverMissingHelp.
  ///
  /// In en, this message translates to:
  /// **'Start vMix, or select this source on the TV. You can leave a spare screen as it is.'**
  String get receiverMissingHelp;

  /// No description provided for @receiverGap.
  ///
  /// In en, this message translates to:
  /// **'Audio gap · {ms} ms'**
  String receiverGap(String ms);

  /// No description provided for @receiverLive.
  ///
  /// In en, this message translates to:
  /// **'On air at the receiver'**
  String get receiverLive;

  /// No description provided for @receiverPreview.
  ///
  /// In en, this message translates to:
  /// **'Preview at the receiver'**
  String get receiverPreview;

  /// No description provided for @planCheckAtBooth.
  ///
  /// In en, this message translates to:
  /// **'Check the rundown on the booth computer. This booth does not support checks from the browser.'**
  String get planCheckAtBooth;

  /// No description provided for @planCheckMonitor.
  ///
  /// In en, this message translates to:
  /// **'To check the rundown, ask the booth operator or take browser control.'**
  String get planCheckMonitor;

  /// No description provided for @planCheckFilesLive.
  ///
  /// In en, this message translates to:
  /// **'Check files'**
  String get planCheckFilesLive;

  /// No description provided for @planCheckWaitLive.
  ///
  /// In en, this message translates to:
  /// **'On air, only files and library items are checked'**
  String get planCheckWaitLive;

  /// No description provided for @planCheckAfterLive.
  ///
  /// In en, this message translates to:
  /// **'The files are checked. Only the slide layouts wait until the service ends.'**
  String get planCheckAfterLive;

  /// No description provided for @planRecheckFiles.
  ///
  /// In en, this message translates to:
  /// **'Check files again'**
  String get planRecheckFiles;

  /// No description provided for @readySlidesPending.
  ///
  /// In en, this message translates to:
  /// **'Slide layouts not checked'**
  String get readySlidesPending;

  /// No description provided for @clipSeconds.
  ///
  /// In en, this message translates to:
  /// **'{time} s'**
  String clipSeconds(String time);

  /// No description provided for @liveScreenHide.
  ///
  /// In en, this message translates to:
  /// **'Hide picture on {screen}'**
  String liveScreenHide(String screen);

  /// No description provided for @liveScreenShow.
  ///
  /// In en, this message translates to:
  /// **'Show current picture on {screen}'**
  String liveScreenShow(String screen);

  /// No description provided for @livePictureOnly.
  ///
  /// In en, this message translates to:
  /// **'Audio continues'**
  String get livePictureOnly;

  /// No description provided for @libraryMotionPreview.
  ///
  /// In en, this message translates to:
  /// **'Play preview'**
  String get libraryMotionPreview;

  /// No description provided for @librarySeekHint.
  ///
  /// In en, this message translates to:
  /// **'Select a point to preview it. Press Space to play or pause.'**
  String get librarySeekHint;

  /// No description provided for @lyricScopeWordsHint.
  ///
  /// In en, this message translates to:
  /// **'Compare the lyrics with available references'**
  String get lyricScopeWordsHint;

  /// No description provided for @lyricScopeSlidesHint.
  ///
  /// In en, this message translates to:
  /// **'Suggest a new slide if the lyrics do not fit'**
  String get lyricScopeSlidesHint;

  /// No description provided for @bibleSearch.
  ///
  /// In en, this message translates to:
  /// **'Find Scripture'**
  String get bibleSearch;

  /// No description provided for @bibleSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Reference or verse text'**
  String get bibleSearchHint;

  /// No description provided for @biblePreview.
  ///
  /// In en, this message translates to:
  /// **'Preview slides'**
  String get biblePreview;

  /// No description provided for @bibleSearchResults.
  ///
  /// In en, this message translates to:
  /// **'Results'**
  String get bibleSearchResults;

  /// No description provided for @bibleSplitAcross.
  ///
  /// In en, this message translates to:
  /// **'Split into slides'**
  String get bibleSplitAcross;

  /// No description provided for @rundownText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get rundownText;

  /// No description provided for @rundownTextHint.
  ///
  /// In en, this message translates to:
  /// **'Type or paste text'**
  String get rundownTextHint;

  /// No description provided for @libraryLiturgy.
  ///
  /// In en, this message translates to:
  /// **'Liturgy'**
  String get libraryLiturgy;

  /// No description provided for @lyricLanguages.
  ///
  /// In en, this message translates to:
  /// **'Lyric languages'**
  String get lyricLanguages;

  /// No description provided for @lyricAddTranslation.
  ///
  /// In en, this message translates to:
  /// **'Add translation'**
  String get lyricAddTranslation;

  /// No description provided for @lyricTranslate.
  ///
  /// In en, this message translates to:
  /// **'Translation'**
  String get lyricTranslate;

  /// No description provided for @lyricLead.
  ///
  /// In en, this message translates to:
  /// **'Main'**
  String get lyricLead;

  /// No description provided for @lyricTranslationPlace.
  ///
  /// In en, this message translates to:
  /// **'Translation'**
  String get lyricTranslationPlace;

  /// No description provided for @lyricBelow.
  ///
  /// In en, this message translates to:
  /// **'Below main'**
  String get lyricBelow;

  /// No description provided for @lyricAbove.
  ///
  /// In en, this message translates to:
  /// **'Above main'**
  String get lyricAbove;

  /// No description provided for @lyricSung.
  ///
  /// In en, this message translates to:
  /// **'Sung in'**
  String get lyricSung;

  /// No description provided for @lyricFormat.
  ///
  /// In en, this message translates to:
  /// **'Format'**
  String get lyricFormat;

  /// No description provided for @lyricSingle.
  ///
  /// In en, this message translates to:
  /// **'One language'**
  String get lyricSingle;

  /// No description provided for @lyricMulti.
  ///
  /// In en, this message translates to:
  /// **'Multilingual'**
  String get lyricMulti;

  /// No description provided for @lyricMultiExample.
  ///
  /// In en, this message translates to:
  /// **'Multilingual example'**
  String get lyricMultiExample;

  /// No description provided for @lyricExamplePairs.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 pair} other{{count} pairs}}'**
  String lyricExamplePairs(int count);

  /// No description provided for @lyricFindGap.
  ///
  /// In en, this message translates to:
  /// **'Find empty line'**
  String get lyricFindGap;

  /// No description provided for @lyricTwoScreens.
  ///
  /// In en, this message translates to:
  /// **'Show both screens'**
  String get lyricTwoScreens;

  /// No description provided for @lyricEnlarge.
  ///
  /// In en, this message translates to:
  /// **'Enlarge one screen'**
  String get lyricEnlarge;

  /// No description provided for @lyricSaveUnconfirmed.
  ///
  /// In en, this message translates to:
  /// **'The booth hasn’t confirmed the lyrics. Save your open draft again to check.'**
  String get lyricSaveUnconfirmed;

  /// No description provided for @lyricDiscardTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard the lyric draft?'**
  String get lyricDiscardTitle;

  /// No description provided for @lyricDiscardBody.
  ///
  /// In en, this message translates to:
  /// **'You will lose unsaved lyric changes. The layouts you saved will stay in effect.'**
  String get lyricDiscardBody;

  /// No description provided for @lyricDiscard.
  ///
  /// In en, this message translates to:
  /// **'Discard lyric draft'**
  String get lyricDiscard;

  /// No description provided for @lyricStyleHelp.
  ///
  /// In en, this message translates to:
  /// **'Lyric changes apply to all cards that use this song'**
  String get lyricStyleHelp;

  /// No description provided for @lyricMoreLang.
  ///
  /// In en, this message translates to:
  /// **'Add language'**
  String get lyricMoreLang;

  /// No description provided for @lyricPasteColumn.
  ///
  /// In en, this message translates to:
  /// **'Paste lyrics'**
  String get lyricPasteColumn;

  /// No description provided for @lyricLinesHelp.
  ///
  /// In en, this message translates to:
  /// **'Paste one line for each lyric line. The app skips blank lines and section names in brackets.'**
  String get lyricLinesHelp;

  /// No description provided for @lyricPaired.
  ///
  /// In en, this message translates to:
  /// **'All lines paired'**
  String get lyricPaired;

  /// No description provided for @lyricRemaining.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 line missing} other{{count} lines missing}}'**
  String lyricRemaining(int count);

  /// No description provided for @lyricField.
  ///
  /// In en, this message translates to:
  /// **'{name} line {line}'**
  String lyricField(String name, int line);

  /// No description provided for @lyricLineCount.
  ///
  /// In en, this message translates to:
  /// **'{total} of {lines} lines'**
  String lyricLineCount(int total, int lines);

  /// No description provided for @lyricCheckLanguage.
  ///
  /// In en, this message translates to:
  /// **'Select the language of this column'**
  String get lyricCheckLanguage;

  /// No description provided for @lyricDetected.
  ///
  /// In en, this message translates to:
  /// **'Detected · {name}'**
  String lyricDetected(String name);

  /// No description provided for @songLanguage.
  ///
  /// In en, this message translates to:
  /// **'{code, select, id{Indonesian} en{English} zh{Chinese} af{Afrikaans} bbc{Batak Toba} ceb{Cebuano} cs{Czech} da{Danish} de{German} es{Spanish} fi{Finnish} fil{Filipino} fr{French} hi{Hindi} hu{Hungarian} it{Italian} ja{Japanese} jv{Javanese} ko{Korean} la{Latin} ms{Malay} nia{Nias} nl{Dutch} no{Norwegian} pl{Polish} pt{Portuguese} ro{Romanian} ru{Russian} su{Sundanese} sv{Swedish} sw{Swahili} ta{Tamil} th{Thai} uk{Ukrainian} vi{Vietnamese} yo{Yoruba} zu{Zulu} other{{code}}}'**
  String songLanguage(String code);

  /// No description provided for @lyricNoSave.
  ///
  /// In en, this message translates to:
  /// **'Save after the song leaves the screen'**
  String get lyricNoSave;

  /// No description provided for @lyricKeepPages.
  ///
  /// In en, this message translates to:
  /// **'Keep song slides'**
  String get lyricKeepPages;

  /// No description provided for @lyricOnePair.
  ///
  /// In en, this message translates to:
  /// **'1 pair per slide'**
  String get lyricOnePair;

  /// No description provided for @lyricTwoPairs.
  ///
  /// In en, this message translates to:
  /// **'Up to 2 pairs per slide'**
  String get lyricTwoPairs;

  /// No description provided for @lyricSourcePage.
  ///
  /// In en, this message translates to:
  /// **'Lyric slide {n}'**
  String lyricSourcePage(int n);

  /// No description provided for @lyricPaging.
  ///
  /// In en, this message translates to:
  /// **'Slide breaks'**
  String get lyricPaging;

  /// No description provided for @lyricRemoveTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove the “{name}” column?'**
  String lyricRemoveTitle(String name);

  /// No description provided for @lyricRemoveDetails.
  ///
  /// In en, this message translates to:
  /// **'All slides will use the other languages after you save'**
  String get lyricRemoveDetails;

  /// No description provided for @lyricRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove language'**
  String get lyricRemove;

  /// No description provided for @lyricCardPages.
  ///
  /// In en, this message translates to:
  /// **'All screens · {source, plural, =1{1 lyric slide} other{{source} lyric slides}} · {count, plural, =1{1 slide} other{{count} slides}} on this card'**
  String lyricCardPages(int source, int count);

  /// No description provided for @lyricShared.
  ///
  /// In en, this message translates to:
  /// **'All screens · {count, plural, =1{1 slide} other{{count} slides}}'**
  String lyricShared(int count);

  /// No description provided for @lyricFitBox.
  ///
  /// In en, this message translates to:
  /// **'The text shrinks to fit. Make the box taller to use larger text.'**
  String get lyricFitBox;

  /// No description provided for @lyricWrongLanguage.
  ///
  /// In en, this message translates to:
  /// **'Another column uses this language.'**
  String get lyricWrongLanguage;

  /// No description provided for @planSung.
  ///
  /// In en, this message translates to:
  /// **'Sung in'**
  String get planSung;

  /// No description provided for @valueNone.
  ///
  /// In en, this message translates to:
  /// **'Not chosen'**
  String get valueNone;

  /// No description provided for @planSungTip.
  ///
  /// In en, this message translates to:
  /// **'Sung in. Saves the language on this card. The lyrics on the screens stay the same. Select a different language to change it.'**
  String get planSungTip;

  /// No description provided for @planLanguageCheck.
  ///
  /// In en, this message translates to:
  /// **'The display uses a different main language. Check the lyrics.'**
  String get planLanguageCheck;

  /// No description provided for @planReading.
  ///
  /// In en, this message translates to:
  /// **'Reading text'**
  String get planReading;

  /// No description provided for @planPrepareReading.
  ///
  /// In en, this message translates to:
  /// **'Prepare slides'**
  String get planPrepareReading;

  /// No description provided for @planUseReading.
  ///
  /// In en, this message translates to:
  /// **'Save to card'**
  String get planUseReading;

  /// No description provided for @planReadingChanged.
  ///
  /// In en, this message translates to:
  /// **'The reading or card changed. Check the latest text from myPlan.'**
  String get planReadingChanged;

  /// No description provided for @readingEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit liturgy'**
  String get readingEdit;

  /// No description provided for @readingSplit.
  ///
  /// In en, this message translates to:
  /// **'Split for Broadcast'**
  String get readingSplit;

  /// No description provided for @readingOutput.
  ///
  /// In en, this message translates to:
  /// **'Broadcast output'**
  String get readingOutput;

  /// No description provided for @readingHint.
  ///
  /// In en, this message translates to:
  /// **'Press Enter for a new line. A blank line or a change of speaker starts a new Audience slide.'**
  String get readingHint;

  /// No description provided for @readingPage.
  ///
  /// In en, this message translates to:
  /// **'Audience slide {page}'**
  String readingPage(int page);

  /// No description provided for @readingPart.
  ///
  /// In en, this message translates to:
  /// **'Part {part} of {count}'**
  String readingPart(int part, int count);

  /// No description provided for @readingParts.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 part} other{{count} parts}}'**
  String readingParts(int count);

  /// No description provided for @readingPosition.
  ///
  /// In en, this message translates to:
  /// **'Slide {page} · Part {part}/{count}'**
  String readingPosition(int page, int part, int count);

  /// No description provided for @readingKeep.
  ///
  /// In en, this message translates to:
  /// **'Audience stays on slide {page}'**
  String readingKeep(int page);

  /// No description provided for @readingChange.
  ///
  /// In en, this message translates to:
  /// **'Both screens change'**
  String get readingChange;

  /// No description provided for @readingSummary.
  ///
  /// In en, this message translates to:
  /// **'{pages, plural, =1{1 Audience slide} other{{pages} Audience slides}} · {parts, plural, =1{1 part} other{{parts} parts}}'**
  String readingSummary(int pages, int parts);

  /// No description provided for @readingPreviewPart.
  ///
  /// In en, this message translates to:
  /// **'Preview part {part}'**
  String readingPreviewPart(int part);

  /// No description provided for @readingNoTarget.
  ///
  /// In en, this message translates to:
  /// **'Select an available Broadcast output'**
  String get readingNoTarget;

  /// No description provided for @readingUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Add Broadcast in Outputs to split the reading'**
  String get readingUnavailable;

  /// No description provided for @readingLocked.
  ///
  /// In en, this message translates to:
  /// **'Save changes after this reading leaves the screen'**
  String get readingLocked;

  /// No description provided for @readingEnd.
  ///
  /// In en, this message translates to:
  /// **'End of Audience slide'**
  String get readingEnd;

  /// No description provided for @readingTip.
  ///
  /// In en, this message translates to:
  /// **'Choose the number of lines in each part. The rest stay on this slide.'**
  String get readingTip;

  /// No description provided for @readingOneLine.
  ///
  /// In en, this message translates to:
  /// **'Press Enter in the text to start another line'**
  String get readingOneLine;

  /// No description provided for @readingEditLine.
  ///
  /// In en, this message translates to:
  /// **'Go to text'**
  String get readingEditLine;

  /// No description provided for @readingNextPart.
  ///
  /// In en, this message translates to:
  /// **'Next part'**
  String get readingNextPart;

  /// No description provided for @readingPreviousPart.
  ///
  /// In en, this message translates to:
  /// **'Previous part'**
  String get readingPreviousPart;

  /// No description provided for @readingStart.
  ///
  /// In en, this message translates to:
  /// **'Type or paste the text to see its parts'**
  String get readingStart;

  /// No description provided for @readingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'In Live, press Space to advance one part'**
  String get readingSubtitle;

  /// No description provided for @readingMissing.
  ///
  /// In en, this message translates to:
  /// **'Broadcast output unavailable. Check Outputs.'**
  String get readingMissing;

  /// No description provided for @readingLines.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 line} other{{count} lines}}'**
  String readingLines(int count);

  /// No description provided for @readingPartsTab.
  ///
  /// In en, this message translates to:
  /// **'Broadcast parts'**
  String get readingPartsTab;

  /// No description provided for @readingNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get readingNext;

  /// No description provided for @readingFinish.
  ///
  /// In en, this message translates to:
  /// **'End of reading'**
  String get readingFinish;

  /// No description provided for @readingCount.
  ///
  /// In en, this message translates to:
  /// **'Lines in part {page}.{part}'**
  String readingCount(int page, int part);

  /// No description provided for @readingStep.
  ///
  /// In en, this message translates to:
  /// **'Space · Next part'**
  String get readingStep;

  /// No description provided for @liturgyNew.
  ///
  /// In en, this message translates to:
  /// **'Create liturgy'**
  String get liturgyNew;

  /// No description provided for @liturgyTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get liturgyTitle;

  /// No description provided for @liturgyText.
  ///
  /// In en, this message translates to:
  /// **'Liturgy text'**
  String get liturgyText;

  /// No description provided for @liturgyPaste.
  ///
  /// In en, this message translates to:
  /// **'Paste a creed, prayer, or responsive reading'**
  String get liturgyPaste;

  /// No description provided for @liturgyBreakHint.
  ///
  /// In en, this message translates to:
  /// **'Start each part with Leader:, Congregation: or All:. Add a blank line for a new slide.'**
  String get liturgyBreakHint;

  /// No description provided for @liturgyEmpty.
  ///
  /// In en, this message translates to:
  /// **'Add a creed, prayer or responsive reading'**
  String get liturgyEmpty;

  /// No description provided for @liturgyNoMatch.
  ///
  /// In en, this message translates to:
  /// **'No liturgy found'**
  String get liturgyNoMatch;

  /// No description provided for @liturgySave.
  ///
  /// In en, this message translates to:
  /// **'Save to library'**
  String get liturgySave;

  /// No description provided for @planAttachmentAtReference.
  ///
  /// In en, this message translates to:
  /// **'Insert at requested position'**
  String get planAttachmentAtReference;

  /// No description provided for @planAttachmentLockedPosition.
  ///
  /// In en, this message translates to:
  /// **'Template position locked. Select another position.'**
  String get planAttachmentLockedPosition;

  /// No description provided for @planAttachmentSlideUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Slide unavailable. Select another slide in the reference.'**
  String get planAttachmentSlideUnavailable;

  /// No description provided for @planAttachmentSlideOnAir.
  ///
  /// In en, this message translates to:
  /// **'Live still has this presentation selected. Switch to another card in Live before you insert the attachment.'**
  String get planAttachmentSlideOnAir;

  /// No description provided for @planAttachmentUse.
  ///
  /// In en, this message translates to:
  /// **'Use in card'**
  String get planAttachmentUse;

  /// No description provided for @planAttachmentAfter.
  ///
  /// In en, this message translates to:
  /// **'Add after card'**
  String get planAttachmentAfter;

  /// No description provided for @planAttachmentPlaced.
  ///
  /// In en, this message translates to:
  /// **'Attachment added'**
  String get planAttachmentPlaced;

  /// No description provided for @planPlacementLabel.
  ///
  /// In en, this message translates to:
  /// **'Placement'**
  String get planPlacementLabel;

  /// No description provided for @planPlacementBefore.
  ///
  /// In en, this message translates to:
  /// **'Before'**
  String get planPlacementBefore;

  /// No description provided for @planPlacementAfter.
  ///
  /// In en, this message translates to:
  /// **'After'**
  String get planPlacementAfter;

  /// No description provided for @planPlacementReference.
  ///
  /// In en, this message translates to:
  /// **'{position} {item}{slide}'**
  String planPlacementReference(String position, String item, String slide);

  /// No description provided for @planPlacementMissing.
  ///
  /// In en, this message translates to:
  /// **'The placement reference is missing.'**
  String get planPlacementMissing;

  /// No description provided for @planPlacementOpen.
  ///
  /// In en, this message translates to:
  /// **'Open reference'**
  String get planPlacementOpen;

  /// No description provided for @planAttachmentCardChanged.
  ///
  /// In en, this message translates to:
  /// **'Card changed. Reopen it to add the file.'**
  String get planAttachmentCardChanged;

  /// No description provided for @cardPresetSaved.
  ///
  /// In en, this message translates to:
  /// **'Display saved'**
  String get cardPresetSaved;

  /// No description provided for @cardDisplayNext.
  ///
  /// In en, this message translates to:
  /// **'Shows from the next slide.'**
  String get cardDisplayNext;

  /// No description provided for @mediaDisplayNext.
  ///
  /// In en, this message translates to:
  /// **'Saved. Select the media card again in Live.'**
  String get mediaDisplayNext;

  /// No description provided for @cardPresetOnReturn.
  ///
  /// In en, this message translates to:
  /// **'Saved. The live card changes next time you show it.'**
  String get cardPresetOnReturn;

  /// No description provided for @cardSelect.
  ///
  /// In en, this message translates to:
  /// **'Select cards'**
  String get cardSelect;

  /// No description provided for @cardEndSelection.
  ///
  /// In en, this message translates to:
  /// **'End card selection'**
  String get cardEndSelection;

  /// No description provided for @cardSelectHint.
  ///
  /// In en, this message translates to:
  /// **'Select a card. Shift-click selects a range.'**
  String get cardSelectHint;

  /// No description provided for @cardSelectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get cardSelectAll;

  /// No description provided for @selectAllSlides.
  ///
  /// In en, this message translates to:
  /// **'Select all slides'**
  String get selectAllSlides;

  /// No description provided for @selectSlide.
  ///
  /// In en, this message translates to:
  /// **'Select slide'**
  String get selectSlide;

  /// No description provided for @deselectSlide.
  ///
  /// In en, this message translates to:
  /// **'Deselect slide'**
  String get deselectSlide;

  /// No description provided for @copySlideText.
  ///
  /// In en, this message translates to:
  /// **'Copy slide text'**
  String get copySlideText;

  /// No description provided for @slidesCopied.
  ///
  /// In en, this message translates to:
  /// **'Text copied'**
  String get slidesCopied;

  /// No description provided for @slidesCopyFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not copy the text. Try again.'**
  String get slidesCopyFailed;

  /// No description provided for @cueForNext.
  ///
  /// In en, this message translates to:
  /// **'Cue this slide'**
  String get cueForNext;

  /// No description provided for @expandSegment.
  ///
  /// In en, this message translates to:
  /// **'Show segment cards'**
  String get expandSegment;

  /// No description provided for @collapseSegment.
  ///
  /// In en, this message translates to:
  /// **'Hide segment cards'**
  String get collapseSegment;

  /// No description provided for @copyContentText.
  ///
  /// In en, this message translates to:
  /// **'Copy text'**
  String get copyContentText;

  /// No description provided for @editStageMessage.
  ///
  /// In en, this message translates to:
  /// **'Edit message before sending'**
  String get editStageMessage;

  /// No description provided for @selectSameKind.
  ///
  /// In en, this message translates to:
  /// **'Select cards of this type'**
  String get selectSameKind;

  /// No description provided for @selectCard.
  ///
  /// In en, this message translates to:
  /// **'Select card'**
  String get selectCard;

  /// No description provided for @deselectCard.
  ///
  /// In en, this message translates to:
  /// **'Deselect card'**
  String get deselectCard;

  /// No description provided for @openDetails.
  ///
  /// In en, this message translates to:
  /// **'View details'**
  String get openDetails;

  /// No description provided for @slidesSelected.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 slide selected} other{{n} slides selected}}'**
  String slidesSelected(int n);

  /// No description provided for @cardSelectNone.
  ///
  /// In en, this message translates to:
  /// **'Deselect all'**
  String get cardSelectNone;

  /// No description provided for @cardMove.
  ///
  /// In en, this message translates to:
  /// **'Move to segment'**
  String get cardMove;

  /// No description provided for @cardMoveChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose a segment'**
  String get cardMoveChoose;

  /// No description provided for @cardMoveNamed.
  ///
  /// In en, this message translates to:
  /// **'Move “{name}” to a segment'**
  String cardMoveNamed(String name);

  /// No description provided for @cardMoveHint.
  ///
  /// In en, this message translates to:
  /// **'Move selected cards to the end of a segment'**
  String get cardMoveHint;

  /// No description provided for @cardMoved.
  ///
  /// In en, this message translates to:
  /// **'Moved to {name}'**
  String cardMoved(String name);

  /// No description provided for @cardMoveToTip.
  ///
  /// In en, this message translates to:
  /// **'Move to “{name}”. Puts the card at the end of that segment. Undo returns the card.'**
  String cardMoveToTip(String name);

  /// No description provided for @cardDisplayPartial.
  ///
  /// In en, this message translates to:
  /// **'Only slides, pictures and videos will change'**
  String get cardDisplayPartial;

  /// No description provided for @cardDisplayNone.
  ///
  /// In en, this message translates to:
  /// **'Select a slide, picture or video card'**
  String get cardDisplayNone;

  /// No description provided for @cardCopyFrom.
  ///
  /// In en, this message translates to:
  /// **'Copy layout from {title}'**
  String cardCopyFrom(String title);

  /// No description provided for @cardCopyChoose.
  ///
  /// In en, this message translates to:
  /// **'Copy a card layout…'**
  String get cardCopyChoose;

  /// No description provided for @cardCopyScope.
  ///
  /// In en, this message translates to:
  /// **'The layout from “{title}” will replace the layouts on the other selected cards. Content and playback stay the same.'**
  String cardCopyScope(String title);

  /// No description provided for @cardCopyUse.
  ///
  /// In en, this message translates to:
  /// **'Copy layout'**
  String get cardCopyUse;

  /// No description provided for @cardBatchTitle.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Change the layout of this card?} other{Change the layout of {count} cards?}}'**
  String cardBatchTitle(int count);

  /// No description provided for @cardBatchReset.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{This replaces the custom layout on one card} other{This replaces custom layouts on {count} cards}}'**
  String cardBatchReset(int count);

  /// No description provided for @cardBatchSaved.
  ///
  /// In en, this message translates to:
  /// **'Display saved for {count} cards'**
  String cardBatchSaved(int count);

  /// No description provided for @cardSelectedCount.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 card selected} other{{n} cards selected}}'**
  String cardSelectedCount(int n);

  /// No description provided for @cardMixedPresets.
  ///
  /// In en, this message translates to:
  /// **'Mixed display settings'**
  String get cardMixedPresets;

  /// No description provided for @cardNoPreset.
  ///
  /// In en, this message translates to:
  /// **'No preset'**
  String get cardNoPreset;

  /// No description provided for @cardCustomize.
  ///
  /// In en, this message translates to:
  /// **'Customize for this card'**
  String get cardCustomize;

  /// No description provided for @hideBroadcastContent.
  ///
  /// In en, this message translates to:
  /// **'Hide content on Broadcast'**
  String get hideBroadcastContent;

  /// No description provided for @presetDefaults.
  ///
  /// In en, this message translates to:
  /// **'Defaults by content type'**
  String get presetDefaults;

  /// No description provided for @presetBack.
  ///
  /// In en, this message translates to:
  /// **'Back to preset'**
  String get presetBack;

  /// No description provided for @presetAutoOn.
  ///
  /// In en, this message translates to:
  /// **'Apply presets automatically'**
  String get presetAutoOn;

  /// No description provided for @presetNew.
  ///
  /// In en, this message translates to:
  /// **'Add preset'**
  String get presetNew;

  /// No description provided for @presetNewName.
  ///
  /// In en, this message translates to:
  /// **'New preset name'**
  String get presetNewName;

  /// No description provided for @presetAddLayer.
  ///
  /// In en, this message translates to:
  /// **'Add layer'**
  String get presetAddLayer;

  /// No description provided for @addSlideText.
  ///
  /// In en, this message translates to:
  /// **'Slide text (changes with each slide)'**
  String get addSlideText;

  /// No description provided for @addFixedText.
  ///
  /// In en, this message translates to:
  /// **'Fixed text (same on all slides)'**
  String get addFixedText;

  /// No description provided for @textBackground.
  ///
  /// In en, this message translates to:
  /// **'Text background'**
  String get textBackground;

  /// No description provided for @textBackgroundHint.
  ///
  /// In en, this message translates to:
  /// **'It goes behind the main text and follows its width and lines.'**
  String get textBackgroundHint;

  /// No description provided for @textBackgroundStyle.
  ///
  /// In en, this message translates to:
  /// **'Style'**
  String get textBackgroundStyle;

  /// No description provided for @textBackgroundBox.
  ///
  /// In en, this message translates to:
  /// **'Box'**
  String get textBackgroundBox;

  /// No description provided for @textBackgroundFade.
  ///
  /// In en, this message translates to:
  /// **'Fade'**
  String get textBackgroundFade;

  /// No description provided for @textBackgroundLines.
  ///
  /// In en, this message translates to:
  /// **'Per line'**
  String get textBackgroundLines;

  /// No description provided for @textBackgroundGlass.
  ///
  /// In en, this message translates to:
  /// **'Glass'**
  String get textBackgroundGlass;

  /// No description provided for @textBackgroundSides.
  ///
  /// In en, this message translates to:
  /// **'Side space'**
  String get textBackgroundSides;

  /// No description provided for @textBackgroundEnds.
  ///
  /// In en, this message translates to:
  /// **'Top and bottom space'**
  String get textBackgroundEnds;

  /// No description provided for @textBackgroundRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove text background'**
  String get textBackgroundRemove;

  /// No description provided for @textBackgroundRemoveTip.
  ///
  /// In en, this message translates to:
  /// **'Remove text background. Removes the box behind the text. Ctrl+Z restores it.'**
  String get textBackgroundRemoveTip;

  /// No description provided for @textBackgroundAdd.
  ///
  /// In en, this message translates to:
  /// **'Add text background'**
  String get textBackgroundAdd;

  /// No description provided for @textBackgroundAddTip.
  ///
  /// In en, this message translates to:
  /// **'Add text background. Puts a dark box behind the text and opens its settings. Ctrl+Z removes it.'**
  String get textBackgroundAddTip;

  /// No description provided for @textBackgroundEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit text background'**
  String get textBackgroundEdit;

  /// No description provided for @textBackgroundEditTip.
  ///
  /// In en, this message translates to:
  /// **'Edit text background. Opens the settings of the box behind the text. Nothing changes until you change a setting.'**
  String get textBackgroundEditTip;

  /// No description provided for @shapeForm.
  ///
  /// In en, this message translates to:
  /// **'Shape'**
  String get shapeForm;

  /// No description provided for @shapeRectangle.
  ///
  /// In en, this message translates to:
  /// **'Rectangle'**
  String get shapeRectangle;

  /// No description provided for @shapeEllipse.
  ///
  /// In en, this message translates to:
  /// **'Circle'**
  String get shapeEllipse;

  /// No description provided for @shapeTriangle.
  ///
  /// In en, this message translates to:
  /// **'Triangle'**
  String get shapeTriangle;

  /// No description provided for @shapeRightTriangle.
  ///
  /// In en, this message translates to:
  /// **'Right triangle'**
  String get shapeRightTriangle;

  /// No description provided for @shapeDiamond.
  ///
  /// In en, this message translates to:
  /// **'Diamond'**
  String get shapeDiamond;

  /// No description provided for @shapePolygon.
  ///
  /// In en, this message translates to:
  /// **'Polygon'**
  String get shapePolygon;

  /// No description provided for @shapeStar.
  ///
  /// In en, this message translates to:
  /// **'Star'**
  String get shapeStar;

  /// No description provided for @shapeArrow.
  ///
  /// In en, this message translates to:
  /// **'Arrow'**
  String get shapeArrow;

  /// No description provided for @shapeDoubleArrow.
  ///
  /// In en, this message translates to:
  /// **'Double arrow'**
  String get shapeDoubleArrow;

  /// No description provided for @shapeChevron.
  ///
  /// In en, this message translates to:
  /// **'Chevron'**
  String get shapeChevron;

  /// No description provided for @shapeCross.
  ///
  /// In en, this message translates to:
  /// **'Plus'**
  String get shapeCross;

  /// No description provided for @shapeHeart.
  ///
  /// In en, this message translates to:
  /// **'Heart'**
  String get shapeHeart;

  /// No description provided for @shapeBubble.
  ///
  /// In en, this message translates to:
  /// **'Speech bubble'**
  String get shapeBubble;

  /// No description provided for @shapeLine.
  ///
  /// In en, this message translates to:
  /// **'Line'**
  String get shapeLine;

  /// No description provided for @shapeSides.
  ///
  /// In en, this message translates to:
  /// **'Sides'**
  String get shapeSides;

  /// No description provided for @shapePoints.
  ///
  /// In en, this message translates to:
  /// **'Points'**
  String get shapePoints;

  /// No description provided for @shapeDepth.
  ///
  /// In en, this message translates to:
  /// **'Point depth'**
  String get shapeDepth;

  /// No description provided for @shapeCorner.
  ///
  /// In en, this message translates to:
  /// **'Corner radius'**
  String get shapeCorner;

  /// No description provided for @shapeThickness.
  ///
  /// In en, this message translates to:
  /// **'Thickness'**
  String get shapeThickness;

  /// No description provided for @shapeFill.
  ///
  /// In en, this message translates to:
  /// **'Fill'**
  String get shapeFill;

  /// No description provided for @shapeFillColour.
  ///
  /// In en, this message translates to:
  /// **'Color'**
  String get shapeFillColour;

  /// No description provided for @shapeGradient.
  ///
  /// In en, this message translates to:
  /// **'Gradient'**
  String get shapeGradient;

  /// No description provided for @shapeNoFill.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get shapeNoFill;

  /// No description provided for @shapeGradientEnd.
  ///
  /// In en, this message translates to:
  /// **'End color'**
  String get shapeGradientEnd;

  /// No description provided for @shapeGradientKind.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get shapeGradientKind;

  /// No description provided for @shapeLinear.
  ///
  /// In en, this message translates to:
  /// **'Linear'**
  String get shapeLinear;

  /// No description provided for @shapeRadial.
  ///
  /// In en, this message translates to:
  /// **'Radial'**
  String get shapeRadial;

  /// No description provided for @shapeAngle.
  ///
  /// In en, this message translates to:
  /// **'Direction'**
  String get shapeAngle;

  /// No description provided for @shapeLineStyle.
  ///
  /// In en, this message translates to:
  /// **'Line style'**
  String get shapeLineStyle;

  /// No description provided for @shapeSolid.
  ///
  /// In en, this message translates to:
  /// **'Solid'**
  String get shapeSolid;

  /// No description provided for @shapeDashed.
  ///
  /// In en, this message translates to:
  /// **'Dashes'**
  String get shapeDashed;

  /// No description provided for @shapeDotted.
  ///
  /// In en, this message translates to:
  /// **'Dots'**
  String get shapeDotted;

  /// No description provided for @shapeRotation.
  ///
  /// In en, this message translates to:
  /// **'Rotation'**
  String get shapeRotation;

  /// No description provided for @shapeFlipH.
  ///
  /// In en, this message translates to:
  /// **'Flip horizontally'**
  String get shapeFlipH;

  /// No description provided for @shapeFlipHTip.
  ///
  /// In en, this message translates to:
  /// **'Flip horizontally. Turns the shape over from left to right. Press the button again to restore it.'**
  String get shapeFlipHTip;

  /// No description provided for @shapeFlipV.
  ///
  /// In en, this message translates to:
  /// **'Flip vertically'**
  String get shapeFlipV;

  /// No description provided for @shapeFlipVTip.
  ///
  /// In en, this message translates to:
  /// **'Flip vertically. Turns the shape over from top to bottom. Press the button again to restore it.'**
  String get shapeFlipVTip;

  /// No description provided for @shapeEffects.
  ///
  /// In en, this message translates to:
  /// **'Effects'**
  String get shapeEffects;

  /// No description provided for @shapeShadow.
  ///
  /// In en, this message translates to:
  /// **'Shadow'**
  String get shapeShadow;

  /// No description provided for @shapeSoften.
  ///
  /// In en, this message translates to:
  /// **'Soft edges'**
  String get shapeSoften;

  /// No description provided for @presetSlideText.
  ///
  /// In en, this message translates to:
  /// **'Slide text'**
  String get presetSlideText;

  /// No description provided for @presetFixedText.
  ///
  /// In en, this message translates to:
  /// **'Fixed text'**
  String get presetFixedText;

  /// No description provided for @presetTextSource.
  ///
  /// In en, this message translates to:
  /// **'Text source'**
  String get presetTextSource;

  /// No description provided for @presetVerse.
  ///
  /// In en, this message translates to:
  /// **'Verse text'**
  String get presetVerse;

  /// No description provided for @presetReference.
  ///
  /// In en, this message translates to:
  /// **'Verse reference'**
  String get presetReference;

  /// No description provided for @presetOpacity.
  ///
  /// In en, this message translates to:
  /// **'Opacity'**
  String get presetOpacity;

  /// No description provided for @presetLayers.
  ///
  /// In en, this message translates to:
  /// **'Layers'**
  String get presetLayers;

  /// No description provided for @presetMoveBack.
  ///
  /// In en, this message translates to:
  /// **'Move layer back'**
  String get presetMoveBack;

  /// No description provided for @presetMoveFront.
  ///
  /// In en, this message translates to:
  /// **'Move layer forward'**
  String get presetMoveFront;

  /// No description provided for @liveLyricsDraft.
  ///
  /// In en, this message translates to:
  /// **'Lyric draft'**
  String get liveLyricsDraft;

  /// No description provided for @liveLyricsProtected.
  ///
  /// In en, this message translates to:
  /// **'Changes to the live slide stay off the screens until you select Apply to Live'**
  String get liveLyricsProtected;

  /// No description provided for @liveLyricsPending.
  ///
  /// In en, this message translates to:
  /// **'This draft is not on air'**
  String get liveLyricsPending;

  /// No description provided for @liveDraftPreview.
  ///
  /// In en, this message translates to:
  /// **'Draft, not on air yet'**
  String get liveDraftPreview;

  /// No description provided for @liveLyricsOnAir.
  ///
  /// In en, this message translates to:
  /// **'On air now'**
  String get liveLyricsOnAir;

  /// No description provided for @liveLyricsOffAir.
  ///
  /// In en, this message translates to:
  /// **'These lyrics are no longer live'**
  String get liveLyricsOffAir;

  /// No description provided for @liveLyricsApply.
  ///
  /// In en, this message translates to:
  /// **'Apply to Live'**
  String get liveLyricsApply;

  /// No description provided for @liveLyricsDefer.
  ///
  /// In en, this message translates to:
  /// **'Save without showing'**
  String get liveLyricsDefer;

  /// No description provided for @liveLyricsDeferHint.
  ///
  /// In en, this message translates to:
  /// **'Keep the current words on screen. Select the slide again or advance to use the new lyrics.'**
  String get liveLyricsDeferHint;

  /// No description provided for @liveLyricsSave.
  ///
  /// In en, this message translates to:
  /// **'Save changes'**
  String get liveLyricsSave;

  /// No description provided for @quickLyricsInsert.
  ///
  /// In en, this message translates to:
  /// **'Insert slide'**
  String get quickLyricsInsert;

  /// No description provided for @quickLyricsAfter.
  ///
  /// In en, this message translates to:
  /// **'After {slide}'**
  String quickLyricsAfter(String slide);

  /// No description provided for @quickLyricsRepeat.
  ///
  /// In en, this message translates to:
  /// **'Changes apply to every repeat of this section'**
  String get quickLyricsRepeat;

  /// No description provided for @quickLyricsAuto.
  ///
  /// In en, this message translates to:
  /// **'Changes save automatically'**
  String get quickLyricsAuto;

  /// No description provided for @quickLyricsMissing.
  ///
  /// In en, this message translates to:
  /// **'This lyric slide is unavailable.'**
  String get quickLyricsMissing;

  /// No description provided for @quickLyricsReadOnly.
  ///
  /// In en, this message translates to:
  /// **'You can view these lyrics. Only the operator can edit them.'**
  String get quickLyricsReadOnly;

  /// No description provided for @quickLyricsBlank.
  ///
  /// In en, this message translates to:
  /// **'Enter lyrics to save this slide'**
  String get quickLyricsBlank;

  /// No description provided for @quickLyricsOffline.
  ///
  /// In en, this message translates to:
  /// **'The booth is offline. Keep this draft open.'**
  String get quickLyricsOffline;

  /// No description provided for @quickLyricsFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save these lyrics. Your draft is still here.'**
  String get quickLyricsFailed;

  /// No description provided for @quickLyricsLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading lyrics…'**
  String get quickLyricsLoading;

  /// No description provided for @liveAddMissing.
  ///
  /// In en, this message translates to:
  /// **'The original segment is no longer available. Check the rundown.'**
  String get liveAddMissing;

  /// No description provided for @liveMediaMoved.
  ///
  /// In en, this message translates to:
  /// **'The target card moved or was removed. Close this panel and choose the destination again.'**
  String get liveMediaMoved;

  /// No description provided for @liveAddWaiting.
  ///
  /// In en, this message translates to:
  /// **'Wait for the file transfer to finish'**
  String get liveAddWaiting;

  /// No description provided for @liveAddSong.
  ///
  /// In en, this message translates to:
  /// **'Add song'**
  String get liveAddSong;

  /// No description provided for @liveAddText.
  ///
  /// In en, this message translates to:
  /// **'Add text'**
  String get liveAddText;

  /// No description provided for @liveInsertAfter.
  ///
  /// In en, this message translates to:
  /// **'Insert slide after this one'**
  String get liveInsertAfter;

  /// No description provided for @liveAddTo.
  ///
  /// In en, this message translates to:
  /// **'Add to {name}'**
  String liveAddTo(String name);

  /// No description provided for @liveEditNext.
  ///
  /// In en, this message translates to:
  /// **'Next slide while editing'**
  String get liveEditNext;

  /// No description provided for @liveAddTitle.
  ///
  /// In en, this message translates to:
  /// **'Song title (optional)'**
  String get liveAddTitle;

  /// No description provided for @deckReview.
  ///
  /// In en, this message translates to:
  /// **'Review file'**
  String get deckReview;

  /// No description provided for @deckNewCopy.
  ///
  /// In en, this message translates to:
  /// **'Replace file'**
  String get deckNewCopy;

  /// No description provided for @deckReference.
  ///
  /// In en, this message translates to:
  /// **'Replace from library'**
  String get deckReference;

  /// No description provided for @deckBefore.
  ///
  /// In en, this message translates to:
  /// **'Current card'**
  String get deckBefore;

  /// No description provided for @deckRangeStart.
  ///
  /// In en, this message translates to:
  /// **'First page'**
  String get deckRangeStart;

  /// No description provided for @deckRangeEnd.
  ///
  /// In en, this message translates to:
  /// **'Last page'**
  String get deckRangeEnd;

  /// No description provided for @deckPageLabel.
  ///
  /// In en, this message translates to:
  /// **'Page {n}'**
  String deckPageLabel(String n);

  /// No description provided for @deckReviewRange.
  ///
  /// In en, this message translates to:
  /// **'Select the new page range before you replace the file'**
  String get deckReviewRange;

  /// No description provided for @deckReviewLive.
  ///
  /// In en, this message translates to:
  /// **'Saving the revision keeps the current slide on air.'**
  String get deckReviewLive;

  /// No description provided for @deckReviewSaved.
  ///
  /// In en, this message translates to:
  /// **'Card updated'**
  String get deckReviewSaved;

  /// No description provided for @deckRisks.
  ///
  /// In en, this message translates to:
  /// **'Pages to check'**
  String get deckRisks;

  /// No description provided for @deckComplex.
  ///
  /// In en, this message translates to:
  /// **'Check text styles, objects and builds against the original. The output uses a still picture.'**
  String get deckComplex;

  /// No description provided for @deckWrap.
  ///
  /// In en, this message translates to:
  /// **'Check for missing characters and text outside the box'**
  String get deckWrap;

  /// No description provided for @deckUnverified.
  ///
  /// In en, this message translates to:
  /// **'The booth rendered this file. Compare it with a PDF from the speaker to check the layout.'**
  String get deckUnverified;

  /// No description provided for @deckFixText.
  ///
  /// In en, this message translates to:
  /// **'Correct text'**
  String get deckFixText;

  /// No description provided for @deckFixParagraph.
  ///
  /// In en, this message translates to:
  /// **'Paragraph'**
  String get deckFixParagraph;

  /// No description provided for @deckCorrections.
  ///
  /// In en, this message translates to:
  /// **'Text changes ({n})'**
  String deckCorrections(String n);

  /// No description provided for @deckDiscardCorrections.
  ///
  /// In en, this message translates to:
  /// **'Close without saving the last changes? Saved changes will remain in the file.'**
  String get deckDiscardCorrections;

  /// No description provided for @deckInvalidParagraph.
  ///
  /// In en, this message translates to:
  /// **'Check the text on page {page}. Enter a short paragraph on one line.'**
  String deckInvalidParagraph(String page);

  /// No description provided for @deckRestoreParagraph.
  ///
  /// In en, this message translates to:
  /// **'Restore original paragraph'**
  String get deckRestoreParagraph;

  /// No description provided for @deckNoFontChoice.
  ///
  /// In en, this message translates to:
  /// **'No suitable replacement. Import a PDF from the speaker.'**
  String get deckNoFontChoice;

  /// No description provided for @deckFixNote.
  ///
  /// In en, this message translates to:
  /// **'Missing fonts · Select replacements.'**
  String get deckFixNote;

  /// No description provided for @deckCorrectPage.
  ///
  /// In en, this message translates to:
  /// **'Text on page {n}'**
  String deckCorrectPage(String n);

  /// No description provided for @slideNewPage.
  ///
  /// In en, this message translates to:
  /// **'New version'**
  String get slideNewPage;

  /// No description provided for @slideTakeRevision.
  ///
  /// In en, this message translates to:
  /// **'The previous version is on air. Select slide {number} to update.'**
  String slideTakeRevision(int number);

  /// No description provided for @deckTakeRevision.
  ///
  /// In en, this message translates to:
  /// **'The previous version is on air. Select a page or press Space to use the copy.'**
  String get deckTakeRevision;

  /// No description provided for @deckChooseRevision.
  ///
  /// In en, this message translates to:
  /// **'The previous file is on air. Select a page from the new file to continue.'**
  String get deckChooseRevision;

  /// No description provided for @deckSourceAgain.
  ///
  /// In en, this message translates to:
  /// **'Import the original PPTX again to correct the text or fonts'**
  String get deckSourceAgain;

  /// No description provided for @deckAmbiguous.
  ///
  /// In en, this message translates to:
  /// **'Cannot apply the correction to this paragraph. Use the original file or a PDF.'**
  String get deckAmbiguous;

  /// No description provided for @deckIssuePage.
  ///
  /// In en, this message translates to:
  /// **'Check page {n}'**
  String deckIssuePage(String n);

  /// No description provided for @deckLabelNew.
  ///
  /// In en, this message translates to:
  /// **'Revision'**
  String get deckLabelNew;

  /// No description provided for @deckResetReview.
  ///
  /// In en, this message translates to:
  /// **'Back to current file'**
  String get deckResetReview;

  /// No description provided for @motionPair.
  ///
  /// In en, this message translates to:
  /// **'{first} and {second}'**
  String motionPair(String first, String second);

  /// No description provided for @motionCount.
  ///
  /// In en, this message translates to:
  /// **'{count} screens'**
  String motionCount(int count);

  /// No description provided for @songAuto.
  ///
  /// In en, this message translates to:
  /// **'Automatic'**
  String get songAuto;

  /// No description provided for @songOutputs.
  ///
  /// In en, this message translates to:
  /// **'Output settings'**
  String get songOutputs;

  /// No description provided for @songSaveHint.
  ///
  /// In en, this message translates to:
  /// **'{name} · Select to save on this card for the audience'**
  String songSaveHint(String name);

  /// No description provided for @songDraftHint.
  ///
  /// In en, this message translates to:
  /// **'{name} · Select to preview on this screen'**
  String songDraftHint(String name);

  /// No description provided for @songMoodHint.
  ///
  /// In en, this message translates to:
  /// **'{name} · myPresenter chooses the animation for each slide.'**
  String songMoodHint(String name);

  /// No description provided for @songEffectHint.
  ///
  /// In en, this message translates to:
  /// **'{name} · Select to use this effect in the preview'**
  String songEffectHint(String name);

  /// No description provided for @songSampleStart.
  ///
  /// In en, this message translates to:
  /// **'Sing with'**
  String get songSampleStart;

  /// No description provided for @songSampleWord.
  ///
  /// In en, this message translates to:
  /// **'joy'**
  String get songSampleWord;

  /// No description provided for @songSampleOld.
  ///
  /// In en, this message translates to:
  /// **'love'**
  String get songSampleOld;

  /// No description provided for @songSearch.
  ///
  /// In en, this message translates to:
  /// **'Find a background'**
  String get songSearch;

  /// No description provided for @songDraftTip.
  ///
  /// In en, this message translates to:
  /// **'Background. Opens the backgrounds for this screen. Press Esc to return without a change.'**
  String get songDraftTip;

  /// No description provided for @songPickTip.
  ///
  /// In en, this message translates to:
  /// **'{name}. Saves this background on the song card for the audience screen. Select Undo to restore the previous background.'**
  String songPickTip(String name);

  /// No description provided for @songDraftPickTip.
  ///
  /// In en, this message translates to:
  /// **'{name}. Changes the background in the preview of this screen. Select Undo to restore the previous background.'**
  String songDraftPickTip(String name);

  /// No description provided for @songFileTip.
  ///
  /// In en, this message translates to:
  /// **'File. Opens your pictures and videos for this screen. Press Esc to return without a change.'**
  String get songFileTip;

  /// No description provided for @songCardTip.
  ///
  /// In en, this message translates to:
  /// **'{name}. Your next change applies to all slides on this card. You can select a single slide instead.'**
  String songCardTip(String name);

  /// No description provided for @songSlideTip.
  ///
  /// In en, this message translates to:
  /// **'{name}. Your next change applies each time this slide appears. Select the card to change all slides.'**
  String songSlideTip(String name);

  /// No description provided for @songAnimationTip.
  ///
  /// In en, this message translates to:
  /// **'Lyric animation. Opens the text effects for the selected screen. Close this section to hide the controls.'**
  String get songAnimationTip;

  /// No description provided for @songByMood.
  ///
  /// In en, this message translates to:
  /// **'By mood'**
  String get songByMood;

  /// No description provided for @songByAnimation.
  ///
  /// In en, this message translates to:
  /// **'Fixed animation'**
  String get songByAnimation;

  /// No description provided for @songAccentTip.
  ///
  /// In en, this message translates to:
  /// **'Highlight words. Sets the effect for specific words on this screen. Select Off to remove the effect.'**
  String get songAccentTip;

  /// No description provided for @songFlowTip.
  ///
  /// In en, this message translates to:
  /// **'When lyrics change. Sets how one slide changes to the next on this screen. Select Off to remove the effect.'**
  String get songFlowTip;

  /// No description provided for @songEntryTip.
  ///
  /// In en, this message translates to:
  /// **'How lyrics appear. Shows moods and fixed animations for this screen. Select Undo to restore the previous choice.'**
  String get songEntryTip;

  /// No description provided for @songFilePriority.
  ///
  /// In en, this message translates to:
  /// **'“{name}” takes priority over other backgrounds on this slide.'**
  String songFilePriority(String name);

  /// No description provided for @songRemoveCardFile.
  ///
  /// In en, this message translates to:
  /// **'Remove the card background file'**
  String get songRemoveCardFile;

  /// No description provided for @songSlidePriority.
  ///
  /// In en, this message translates to:
  /// **'This slide has its own background. Change it in the slide layout.'**
  String get songSlidePriority;

  /// No description provided for @songFixed.
  ///
  /// In en, this message translates to:
  /// **'This slide uses the card background “{name}”. Select the card to change it.'**
  String songFixed(String name);

  /// No description provided for @songScope.
  ///
  /// In en, this message translates to:
  /// **'Background and animation for'**
  String get songScope;

  /// No description provided for @songScopeBackground.
  ///
  /// In en, this message translates to:
  /// **'Background for'**
  String get songScopeBackground;

  /// No description provided for @songScopeMotion.
  ///
  /// In en, this message translates to:
  /// **'Animation for'**
  String get songScopeMotion;

  /// No description provided for @songAnimation.
  ///
  /// In en, this message translates to:
  /// **'Lyric animation'**
  String get songAnimation;

  /// No description provided for @songAlpha.
  ///
  /// In en, this message translates to:
  /// **'{screen} shows lyrics without a background. You can change this in Outputs on the booth computer.'**
  String songAlpha(String screen);

  /// No description provided for @songAlphaTip.
  ///
  /// In en, this message translates to:
  /// **'Output settings. Opens the settings for the audience screen. Close the settings without Apply to cancel.'**
  String get songAlphaTip;

  /// No description provided for @songFile.
  ///
  /// In en, this message translates to:
  /// **'File…'**
  String get songFile;

  /// No description provided for @songUpdateCore.
  ///
  /// In en, this message translates to:
  /// **'Update myPresenter on the booth computer to use moving backgrounds and song moods.'**
  String get songUpdateCore;

  /// No description provided for @songPhrase.
  ///
  /// In en, this message translates to:
  /// **'Select the first and last words'**
  String get songPhrase;

  /// No description provided for @songAccent.
  ///
  /// In en, this message translates to:
  /// **'Highlight words'**
  String get songAccent;

  /// No description provided for @songFlow.
  ///
  /// In en, this message translates to:
  /// **'When lyrics change'**
  String get songFlow;

  /// No description provided for @songReset.
  ///
  /// In en, this message translates to:
  /// **'Reset word effects and transitions'**
  String get songReset;

  /// No description provided for @songResetTip.
  ///
  /// In en, this message translates to:
  /// **'Reset word effects and transitions. Restores the default word effects and transitions on this screen. Select Undo to restore your changes.'**
  String get songResetTip;

  /// No description provided for @songWordTip.
  ///
  /// In en, this message translates to:
  /// **'Select word. Adds an accent to this slide on the selected screens. Select the word again to clear the accent.'**
  String get songWordTip;

  /// No description provided for @songGuide.
  ///
  /// In en, this message translates to:
  /// **'To choose the words, select a slide in “{scope}”.'**
  String songGuide(String scope);

  /// No description provided for @songNoScene.
  ///
  /// In en, this message translates to:
  /// **'The selected background takes priority.'**
  String get songNoScene;

  /// No description provided for @songProtected.
  ///
  /// In en, this message translates to:
  /// **'This output keeps its transparent background.'**
  String get songProtected;

  /// No description provided for @songRestore.
  ///
  /// In en, this message translates to:
  /// **'Follow song mood'**
  String get songRestore;

  /// No description provided for @songProfile.
  ///
  /// In en, this message translates to:
  /// **'Background and lyric animation'**
  String get songProfile;

  /// No description provided for @songDisable.
  ///
  /// In en, this message translates to:
  /// **'Disable automatic motion'**
  String get songDisable;

  /// No description provided for @songProfile1.
  ///
  /// In en, this message translates to:
  /// **'Intimate worship'**
  String get songProfile1;

  /// No description provided for @songProfile2.
  ///
  /// In en, this message translates to:
  /// **'Prayer and surrender'**
  String get songProfile2;

  /// No description provided for @songProfile3.
  ///
  /// In en, this message translates to:
  /// **'Majestic worship'**
  String get songProfile3;

  /// No description provided for @songProfile4.
  ///
  /// In en, this message translates to:
  /// **'Hymn and reverence'**
  String get songProfile4;

  /// No description provided for @songProfile5.
  ///
  /// In en, this message translates to:
  /// **'Joyful praise'**
  String get songProfile5;

  /// No description provided for @songProfile6.
  ///
  /// In en, this message translates to:
  /// **'Gospel celebration'**
  String get songProfile6;

  /// No description provided for @songProfile7.
  ///
  /// In en, this message translates to:
  /// **'Victory and triumph'**
  String get songProfile7;

  /// No description provided for @songProfile8.
  ///
  /// In en, this message translates to:
  /// **'Acoustic and unplugged'**
  String get songProfile8;

  /// No description provided for @songProfile9.
  ///
  /// In en, this message translates to:
  /// **'Soaking worship'**
  String get songProfile9;

  /// No description provided for @songProfile10.
  ///
  /// In en, this message translates to:
  /// **'Build to climax'**
  String get songProfile10;

  /// No description provided for @songAccent1.
  ///
  /// In en, this message translates to:
  /// **'Glow'**
  String get songAccent1;

  /// No description provided for @songAccent2.
  ///
  /// In en, this message translates to:
  /// **'Bring into focus'**
  String get songAccent2;

  /// No description provided for @songAccent3.
  ///
  /// In en, this message translates to:
  /// **'Enlarge briefly'**
  String get songAccent3;

  /// No description provided for @songAccent4.
  ///
  /// In en, this message translates to:
  /// **'Light sweep'**
  String get songAccent4;

  /// No description provided for @songAccent5.
  ///
  /// In en, this message translates to:
  /// **'Show earlier'**
  String get songAccent5;

  /// No description provided for @songAccent6.
  ///
  /// In en, this message translates to:
  /// **'Lift slightly'**
  String get songAccent6;

  /// No description provided for @songFlow1.
  ///
  /// In en, this message translates to:
  /// **'Keep matching words'**
  String get songFlow1;

  /// No description provided for @songFlow2.
  ///
  /// In en, this message translates to:
  /// **'Replace changed lines'**
  String get songFlow2;

  /// No description provided for @songFlow3.
  ///
  /// In en, this message translates to:
  /// **'Fade together'**
  String get songFlow3;

  /// No description provided for @songFlow4.
  ///
  /// In en, this message translates to:
  /// **'Zoom in'**
  String get songFlow4;

  /// No description provided for @songFlow5.
  ///
  /// In en, this message translates to:
  /// **'Hold previous words'**
  String get songFlow5;

  /// No description provided for @songFlow6.
  ///
  /// In en, this message translates to:
  /// **'Slide up'**
  String get songFlow6;

  /// No description provided for @songChangeEntry.
  ///
  /// In en, this message translates to:
  /// **'How lyrics appear'**
  String get songChangeEntry;

  /// No description provided for @songMotionSuggestion.
  ///
  /// In en, this message translates to:
  /// **'Suggested motion'**
  String get songMotionSuggestion;

  /// No description provided for @songAutoEffect.
  ///
  /// In en, this message translates to:
  /// **'Automatic entrance'**
  String get songAutoEffect;

  /// No description provided for @motionLightSweep.
  ///
  /// In en, this message translates to:
  /// **'Sweep of light'**
  String get motionLightSweep;

  /// No description provided for @motionRadiant.
  ///
  /// In en, this message translates to:
  /// **'Worship · Radiant'**
  String get motionRadiant;

  /// No description provided for @motionUnveilLines.
  ///
  /// In en, this message translates to:
  /// **'Open from the center'**
  String get motionUnveilLines;

  /// No description provided for @motionHopeful.
  ///
  /// In en, this message translates to:
  /// **'Worship · Hopeful'**
  String get motionHopeful;

  /// No description provided for @motionCurtainLines.
  ///
  /// In en, this message translates to:
  /// **'Rise behind a mask'**
  String get motionCurtainLines;

  /// No description provided for @motionDawn.
  ///
  /// In en, this message translates to:
  /// **'Worship · Dawn'**
  String get motionDawn;

  /// No description provided for @motionGatherLines.
  ///
  /// In en, this message translates to:
  /// **'Close letter spacing'**
  String get motionGatherLines;

  /// No description provided for @motionSpacious.
  ///
  /// In en, this message translates to:
  /// **'Worship · Spacious'**
  String get motionSpacious;

  /// No description provided for @motionCascadeLetters.
  ///
  /// In en, this message translates to:
  /// **'Falling letters'**
  String get motionCascadeLetters;

  /// No description provided for @motionRain.
  ///
  /// In en, this message translates to:
  /// **'Worship · Rain'**
  String get motionRain;

  /// No description provided for @motionSwingWords.
  ///
  /// In en, this message translates to:
  /// **'Swing by word'**
  String get motionSwingWords;

  /// No description provided for @motionPlayful.
  ///
  /// In en, this message translates to:
  /// **'Gospel · Playful'**
  String get motionPlayful;

  /// No description provided for @motionBounceWords.
  ///
  /// In en, this message translates to:
  /// **'Bounce by word'**
  String get motionBounceWords;

  /// No description provided for @motionGroove.
  ///
  /// In en, this message translates to:
  /// **'Gospel · Groove'**
  String get motionGroove;

  /// No description provided for @motionFoldWords.
  ///
  /// In en, this message translates to:
  /// **'Unfold by word'**
  String get motionFoldWords;

  /// No description provided for @motionConfident.
  ///
  /// In en, this message translates to:
  /// **'Gospel · Confident'**
  String get motionConfident;

  /// No description provided for @motionScatterLetters.
  ///
  /// In en, this message translates to:
  /// **'Scattered letters'**
  String get motionScatterLetters;

  /// No description provided for @motionSparkle.
  ///
  /// In en, this message translates to:
  /// **'Gospel · Sparkle'**
  String get motionSparkle;

  /// No description provided for @motionElasticLines.
  ///
  /// In en, this message translates to:
  /// **'Stretch by line'**
  String get motionElasticLines;

  /// No description provided for @motionCarousel.
  ///
  /// In en, this message translates to:
  /// **'Vertical scroll'**
  String get motionCarousel;

  /// No description provided for @motionAround.
  ///
  /// In en, this message translates to:
  /// **'Opacity of lyrics above and below'**
  String get motionAround;

  /// No description provided for @motionAroundResetTip.
  ///
  /// In en, this message translates to:
  /// **'Reset opacity. Sets the opacity of the lyrics above and below back to the default. Ctrl+Z restores your value.'**
  String get motionAroundResetTip;

  /// No description provided for @motionCarouselHint.
  ///
  /// In en, this message translates to:
  /// **'Vertical scroll · Each slide moves up. You also see the lyrics before and after.'**
  String get motionCarouselHint;

  /// No description provided for @motionCarouselAloneHint.
  ///
  /// In en, this message translates to:
  /// **'Vertical scroll · Each slide moves up. Broadcast shows one lyric at a time.'**
  String get motionCarouselAloneHint;

  /// No description provided for @motionTriumphant.
  ///
  /// In en, this message translates to:
  /// **'Gospel · Triumphant'**
  String get motionTriumphant;

  /// No description provided for @motionEffect.
  ///
  /// In en, this message translates to:
  /// **'Entrance'**
  String get motionEffect;

  /// No description provided for @motionFocusLetters.
  ///
  /// In en, this message translates to:
  /// **'Focus by letter'**
  String get motionFocusLetters;

  /// No description provided for @motionFocusWords.
  ///
  /// In en, this message translates to:
  /// **'Focus by word'**
  String get motionFocusWords;

  /// No description provided for @motionPopWords.
  ///
  /// In en, this message translates to:
  /// **'Pop by word'**
  String get motionPopWords;

  /// No description provided for @motionWaveLetters.
  ///
  /// In en, this message translates to:
  /// **'Letter wave'**
  String get motionWaveLetters;

  /// No description provided for @motionSlideLines.
  ///
  /// In en, this message translates to:
  /// **'Slide in from alternating sides'**
  String get motionSlideLines;

  /// No description provided for @motionZoomLines.
  ///
  /// In en, this message translates to:
  /// **'Zoom in by line'**
  String get motionZoomLines;

  /// No description provided for @motionReflective.
  ///
  /// In en, this message translates to:
  /// **'Worship · Reflective'**
  String get motionReflective;

  /// No description provided for @motionPeaceful.
  ///
  /// In en, this message translates to:
  /// **'Worship · Peaceful'**
  String get motionPeaceful;

  /// No description provided for @motionReverent.
  ///
  /// In en, this message translates to:
  /// **'Worship · Reverent'**
  String get motionReverent;

  /// No description provided for @motionGentle.
  ///
  /// In en, this message translates to:
  /// **'Worship · Gentle'**
  String get motionGentle;

  /// No description provided for @motionMajestic.
  ///
  /// In en, this message translates to:
  /// **'Worship · Majestic'**
  String get motionMajestic;

  /// No description provided for @motionPrayer.
  ///
  /// In en, this message translates to:
  /// **'Worship · Prayer'**
  String get motionPrayer;

  /// No description provided for @motionJoyful.
  ///
  /// In en, this message translates to:
  /// **'Gospel · Joyful'**
  String get motionJoyful;

  /// No description provided for @motionCelebration.
  ///
  /// In en, this message translates to:
  /// **'Gospel · Celebration'**
  String get motionCelebration;

  /// No description provided for @motionDynamic.
  ///
  /// In en, this message translates to:
  /// **'Gospel · Dynamic'**
  String get motionDynamic;

  /// No description provided for @motionBold.
  ///
  /// In en, this message translates to:
  /// **'Gospel · Bold'**
  String get motionBold;

  /// No description provided for @motionBright.
  ///
  /// In en, this message translates to:
  /// **'Gospel · Bright'**
  String get motionBright;

  /// No description provided for @motionSongPreset.
  ///
  /// In en, this message translates to:
  /// **'Song preset'**
  String get motionSongPreset;

  /// No description provided for @motionThisCard.
  ///
  /// In en, this message translates to:
  /// **'This song card'**
  String get motionThisCard;

  /// No description provided for @motionSlide.
  ///
  /// In en, this message translates to:
  /// **'Slide {number}'**
  String motionSlide(int number);

  /// No description provided for @motionFollowSlide.
  ///
  /// In en, this message translates to:
  /// **'Follow shared slide animation'**
  String get motionFollowSlide;

  /// No description provided for @motionFollowCard.
  ///
  /// In en, this message translates to:
  /// **'Follow song card'**
  String get motionFollowCard;

  /// No description provided for @motionFollowPreset.
  ///
  /// In en, this message translates to:
  /// **'Follow song preset'**
  String get motionFollowPreset;

  /// No description provided for @motionSharedScreens.
  ///
  /// In en, this message translates to:
  /// **'Screens without a separate effect'**
  String get motionSharedScreens;

  /// No description provided for @motionStageOnly.
  ///
  /// In en, this message translates to:
  /// **'With an entrance, only the current lyric moves.'**
  String get motionStageOnly;

  /// No description provided for @motionActive.
  ///
  /// In en, this message translates to:
  /// **'Next on {screen} · {source}'**
  String motionActive(String screen, String source);

  /// No description provided for @motionTargets.
  ///
  /// In en, this message translates to:
  /// **'Applies to {screens}'**
  String motionTargets(String screens);

  /// No description provided for @motionExcluded.
  ///
  /// In en, this message translates to:
  /// **'All screens have their own settings for this slide.'**
  String get motionExcluded;

  /// No description provided for @motionRepeat.
  ///
  /// In en, this message translates to:
  /// **'This also applies when the slide repeats.'**
  String get motionRepeat;

  /// No description provided for @motionImmediate.
  ///
  /// In en, this message translates to:
  /// **'Show immediately'**
  String get motionImmediate;

  /// No description provided for @motionScope.
  ///
  /// In en, this message translates to:
  /// **'Apply animation to'**
  String get motionScope;

  /// No description provided for @motionShared.
  ///
  /// In en, this message translates to:
  /// **'Default animation'**
  String get motionShared;

  /// No description provided for @motionOwn.
  ///
  /// In en, this message translates to:
  /// **'Only {name}'**
  String motionOwn(String name);

  /// No description provided for @motionAdaptive.
  ///
  /// In en, this message translates to:
  /// **'Shorten for dense lyrics'**
  String get motionAdaptive;

  /// No description provided for @motionStyle.
  ///
  /// In en, this message translates to:
  /// **'Try a style'**
  String get motionStyle;

  /// No description provided for @motionSharedPreview.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get motionSharedPreview;

  /// No description provided for @motionHere.
  ///
  /// In en, this message translates to:
  /// **'This screen'**
  String get motionHere;

  /// No description provided for @confidenceNext.
  ///
  /// In en, this message translates to:
  /// **'Next card title'**
  String get confidenceNext;

  /// No description provided for @confidenceHost.
  ///
  /// In en, this message translates to:
  /// **'Host'**
  String get confidenceHost;

  /// No description provided for @confidenceSpeaker.
  ///
  /// In en, this message translates to:
  /// **'Speaker'**
  String get confidenceSpeaker;

  /// No description provided for @confidenceLeader.
  ///
  /// In en, this message translates to:
  /// **'Worship leader'**
  String get confidenceLeader;

  /// No description provided for @recoveryOffer.
  ///
  /// In en, this message translates to:
  /// **'Resume session'**
  String get recoveryOffer;

  /// No description provided for @recoveryTime.
  ///
  /// In en, this message translates to:
  /// **'Last shown at {time}'**
  String recoveryTime(String time);

  /// No description provided for @recoveryInspect.
  ///
  /// In en, this message translates to:
  /// **'Check the last slide before you continue. No audio or video starts here.'**
  String get recoveryInspect;

  /// No description provided for @recoveryChanged.
  ///
  /// In en, this message translates to:
  /// **'The content or playing order has changed. Select the correct slide in Live.'**
  String get recoveryChanged;

  /// No description provided for @recoveryMissing.
  ///
  /// In en, this message translates to:
  /// **'The source is unavailable. Check this card in Readiness.'**
  String get recoveryMissing;

  /// No description provided for @recoveryCheckOutputs.
  ///
  /// In en, this message translates to:
  /// **'Check the hidden outputs before you resume'**
  String get recoveryCheckOutputs;

  /// No description provided for @recoveryPrep.
  ///
  /// In en, this message translates to:
  /// **'Cue this slide'**
  String get recoveryPrep;

  /// No description provided for @recoveryReady.
  ///
  /// In en, this message translates to:
  /// **'Slide cued. Press Space to show it.'**
  String get recoveryReady;

  /// No description provided for @recoveryDismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get recoveryDismiss;

  /// No description provided for @recoveryAgain.
  ///
  /// In en, this message translates to:
  /// **'Repeat {n}'**
  String recoveryAgain(String n);

  /// No description provided for @graphicTitle.
  ///
  /// In en, this message translates to:
  /// **'Speaker name or sermon point'**
  String get graphicTitle;

  /// No description provided for @graphicPerson.
  ///
  /// In en, this message translates to:
  /// **'Speaker name'**
  String get graphicPerson;

  /// No description provided for @graphicSermon.
  ///
  /// In en, this message translates to:
  /// **'Sermon point'**
  String get graphicSermon;

  /// No description provided for @graphicRole.
  ///
  /// In en, this message translates to:
  /// **'Role or title (optional)'**
  String get graphicRole;

  /// No description provided for @graphicNote.
  ///
  /// In en, this message translates to:
  /// **'Supporting line (optional)'**
  String get graphicNote;

  /// No description provided for @graphicOn.
  ///
  /// In en, this message translates to:
  /// **'Show on {name}'**
  String graphicOn(String name);

  /// No description provided for @graphicTime.
  ///
  /// In en, this message translates to:
  /// **'Show for'**
  String get graphicTime;

  /// No description provided for @graphicDurationCustom.
  ///
  /// In en, this message translates to:
  /// **'Other duration…'**
  String get graphicDurationCustom;

  /// No description provided for @graphicDurationBounds.
  ///
  /// In en, this message translates to:
  /// **'Duration (1–600 s)'**
  String get graphicDurationBounds;

  /// No description provided for @graphicTimeInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a duration from 1 to 600 seconds.'**
  String get graphicTimeInvalid;

  /// No description provided for @graphicDurationUndo.
  ///
  /// In en, this message translates to:
  /// **'Return to duration options'**
  String get graphicDurationUndo;

  /// No description provided for @graphicHold.
  ///
  /// In en, this message translates to:
  /// **'Until hidden'**
  String get graphicHold;

  /// No description provided for @graphicKeep.
  ///
  /// In en, this message translates to:
  /// **'Save draft'**
  String get graphicKeep;

  /// No description provided for @graphicStyle.
  ///
  /// In en, this message translates to:
  /// **'Text to show'**
  String get graphicStyle;

  /// No description provided for @graphicTooLong.
  ///
  /// In en, this message translates to:
  /// **'Shorten the text to keep it readable'**
  String get graphicTooLong;

  /// No description provided for @graphicSeconds.
  ///
  /// In en, this message translates to:
  /// **'{n} s'**
  String graphicSeconds(String n);

  /// No description provided for @graphicOutput.
  ///
  /// In en, this message translates to:
  /// **'Destination screen'**
  String get graphicOutput;

  /// No description provided for @monitorOpenWindow.
  ///
  /// In en, this message translates to:
  /// **'Open {name} in a window'**
  String monitorOpenWindow(String name);

  /// No description provided for @monitorPinned.
  ///
  /// In en, this message translates to:
  /// **'Keep on top'**
  String get monitorPinned;

  /// No description provided for @monitorFull.
  ///
  /// In en, this message translates to:
  /// **'Full screen'**
  String get monitorFull;

  /// No description provided for @monitorReturn.
  ///
  /// In en, this message translates to:
  /// **'Exit full screen'**
  String get monitorReturn;

  /// No description provided for @monitorClosed.
  ///
  /// In en, this message translates to:
  /// **'Connection lost · last frame {time}'**
  String monitorClosed(String time);

  /// No description provided for @monitorNoFrame.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the first frame'**
  String get monitorNoFrame;

  /// No description provided for @monitorBlocked.
  ///
  /// In en, this message translates to:
  /// **'Allow pop-ups to open the monitor'**
  String get monitorBlocked;

  /// No description provided for @graphicHeadline.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get graphicHeadline;

  /// No description provided for @graphicWrap.
  ///
  /// In en, this message translates to:
  /// **'Split into two lines'**
  String get graphicWrap;

  /// No description provided for @graphicDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get graphicDark;

  /// No description provided for @graphicLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get graphicLight;

  /// No description provided for @graphicBehind.
  ///
  /// In en, this message translates to:
  /// **'Preview background'**
  String get graphicBehind;

  /// No description provided for @graphicBehindTip.
  ///
  /// In en, this message translates to:
  /// **'Preview background. Changes only the background in this preview. Select the previous background to restore it.'**
  String get graphicBehindTip;

  /// No description provided for @graphicPrepare.
  ///
  /// In en, this message translates to:
  /// **'Prepare sermon point'**
  String get graphicPrepare;

  /// No description provided for @graphicChanged.
  ///
  /// In en, this message translates to:
  /// **'The graphic changed. Check the live screen.'**
  String get graphicChanged;

  /// No description provided for @graphicMissing.
  ///
  /// In en, this message translates to:
  /// **'Select an available output'**
  String get graphicMissing;

  /// No description provided for @graphicSaved.
  ///
  /// In en, this message translates to:
  /// **'Graphic ready in Live tools'**
  String get graphicSaved;

  /// No description provided for @recoveryMatch.
  ///
  /// In en, this message translates to:
  /// **'Possible match · page {n}. Check the updated text in Edit.'**
  String recoveryMatch(String n);

  /// No description provided for @recoveryActive.
  ///
  /// In en, this message translates to:
  /// **'The booth has moved on. Check the live position.'**
  String get recoveryActive;

  /// No description provided for @recoveryRetry.
  ///
  /// In en, this message translates to:
  /// **'The booth did not confirm the position. Try again.'**
  String get recoveryRetry;

  /// No description provided for @standby.
  ///
  /// In en, this message translates to:
  /// **'Logo or black screen'**
  String get standby;

  /// No description provided for @standbyShowLogo.
  ///
  /// In en, this message translates to:
  /// **'Show the logo'**
  String get standbyShowLogo;

  /// No description provided for @standbyShowBlack.
  ///
  /// In en, this message translates to:
  /// **'Show a black screen'**
  String get standbyShowBlack;

  /// No description provided for @standbyKeywords.
  ///
  /// In en, this message translates to:
  /// **'logo black blank break standby'**
  String get standbyKeywords;

  /// No description provided for @standbyLogo.
  ///
  /// In en, this message translates to:
  /// **'Logo'**
  String get standbyLogo;

  /// No description provided for @standbyBlack.
  ///
  /// In en, this message translates to:
  /// **'Black screen'**
  String get standbyBlack;

  /// No description provided for @standbyUseBlack.
  ///
  /// In en, this message translates to:
  /// **'Use black'**
  String get standbyUseBlack;

  /// No description provided for @standbyPicture.
  ///
  /// In en, this message translates to:
  /// **'Logo on the screens'**
  String get standbyPicture;

  /// No description provided for @standbyTipOn.
  ///
  /// In en, this message translates to:
  /// **'{label} is on. Press {key} to show the same slide again. A slide that you select also ends it.'**
  String standbyTipOn(String label, String key);

  /// No description provided for @standbyTipLogo.
  ///
  /// In en, this message translates to:
  /// **'Logo ({key}). Shows the logo on all screens except Stage, which keeps the lyrics and timers. Press {key} again to show the same slide.'**
  String standbyTipLogo(String key);

  /// No description provided for @standbyTipBlack.
  ///
  /// In en, this message translates to:
  /// **'Black screen ({key}). All screens except Stage turn black, and Stage keeps the lyrics and timers. Press {key} again to show the same slide.'**
  String standbyTipBlack(String key);

  /// No description provided for @laptopCard.
  ///
  /// In en, this message translates to:
  /// **'Speaker\'s laptop'**
  String get laptopCard;

  /// No description provided for @laptopOpen.
  ///
  /// In en, this message translates to:
  /// **'On the laptop, open'**
  String get laptopOpen;

  /// No description provided for @laptopCode.
  ///
  /// In en, this message translates to:
  /// **'Code'**
  String get laptopCode;

  /// No description provided for @laptopWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the laptop'**
  String get laptopWaiting;

  /// No description provided for @laptopConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting…'**
  String get laptopConnecting;

  /// No description provided for @laptopConnected.
  ///
  /// In en, this message translates to:
  /// **'Laptop connected'**
  String get laptopConnected;

  /// No description provided for @laptopFps.
  ///
  /// In en, this message translates to:
  /// **'{fps} fps'**
  String laptopFps(int fps);

  /// No description provided for @laptopSound.
  ///
  /// In en, this message translates to:
  /// **'with sound'**
  String get laptopSound;

  /// No description provided for @laptopNoSound.
  ///
  /// In en, this message translates to:
  /// **'no sound'**
  String get laptopNoSound;

  /// No description provided for @laptopNoCode.
  ///
  /// In en, this message translates to:
  /// **'No code yet. Check Booth access and the internet connection.'**
  String get laptopNoCode;

  /// No description provided for @laptopStageOn.
  ///
  /// In en, this message translates to:
  /// **'Show the code on Stage'**
  String get laptopStageOn;

  /// No description provided for @laptopStageOff.
  ///
  /// In en, this message translates to:
  /// **'Remove the code from Stage'**
  String get laptopStageOff;

  /// No description provided for @laptopStageText.
  ///
  /// In en, this message translates to:
  /// **'Laptop: {page} · code {code}'**
  String laptopStageText(String page, String code);

  /// No description provided for @laptopDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect laptop'**
  String get laptopDisconnect;

  /// No description provided for @laptopDisconnectTip.
  ///
  /// In en, this message translates to:
  /// **'The speaker can connect again with the same code'**
  String get laptopDisconnectTip;

  /// No description provided for @laptopDisconnectTitle.
  ///
  /// In en, this message translates to:
  /// **'Disconnect the laptop?'**
  String get laptopDisconnectTitle;

  /// No description provided for @laptopDisconnectLive.
  ///
  /// In en, this message translates to:
  /// **'The laptop is on air. The screens keep its last picture until you take another card.'**
  String get laptopDisconnectLive;

  /// No description provided for @readyLaptopNoCode.
  ///
  /// In en, this message translates to:
  /// **'The speaker\'s laptop cannot connect yet. Check Booth access.'**
  String get readyLaptopNoCode;

  /// No description provided for @laptopNoCodeShort.
  ///
  /// In en, this message translates to:
  /// **'No code yet'**
  String get laptopNoCodeShort;

  /// No description provided for @laptopNoAccess.
  ///
  /// In en, this message translates to:
  /// **'No code yet. In Booth access, turn on Allow remote access.'**
  String get laptopNoAccess;

  /// No description provided for @laptopNoGateway.
  ///
  /// In en, this message translates to:
  /// **'No code yet: the booth computer is not connected to the internet. Check its connection.'**
  String get laptopNoGateway;

  /// No description provided for @laptopGettingCode.
  ///
  /// In en, this message translates to:
  /// **'Getting a code…'**
  String get laptopGettingCode;

  /// No description provided for @cancelTip.
  ///
  /// In en, this message translates to:
  /// **'Cancel. Closes without saving. Nothing changes.'**
  String get cancelTip;

  /// No description provided for @closeTip.
  ///
  /// In en, this message translates to:
  /// **'Close. Closes this panel. Nothing is lost.'**
  String get closeTip;

  /// No description provided for @tryAgainTip.
  ///
  /// In en, this message translates to:
  /// **'Try again. Repeats the step that failed. Nothing else changes.'**
  String get tryAgainTip;

  /// No description provided for @clearSearchTip.
  ///
  /// In en, this message translates to:
  /// **'Clear search. Empties the search box. Nothing is deleted.'**
  String get clearSearchTip;

  /// No description provided for @undoTip.
  ///
  /// In en, this message translates to:
  /// **'Undo. Reverses your last change.'**
  String get undoTip;

  /// No description provided for @redoTip.
  ///
  /// In en, this message translates to:
  /// **'Redo. Makes the change that you reversed again.'**
  String get redoTip;

  /// No description provided for @emergencyTip.
  ///
  /// In en, this message translates to:
  /// **'Emergency. Opens Help at the emergency steps. The screens do not change.'**
  String get emergencyTip;

  /// No description provided for @clearBackgroundTip.
  ///
  /// In en, this message translates to:
  /// **'Clear background. Takes the background picture or video off the screens. Press F3 again to restore it.'**
  String get clearBackgroundTip;

  /// No description provided for @liveBackgroundOff.
  ///
  /// In en, this message translates to:
  /// **'Background off'**
  String get liveBackgroundOff;

  /// No description provided for @liveBackgroundOffTip.
  ///
  /// In en, this message translates to:
  /// **'Background off. Shows the background on the screens again. Press F3 to take it off again.'**
  String get liveBackgroundOffTip;

  /// No description provided for @clearPropsTip.
  ///
  /// In en, this message translates to:
  /// **'Clear graphics. Removes graphics from the screens. Ctrl+Z restores them.'**
  String get clearPropsTip;

  /// No description provided for @clearAudioTip.
  ///
  /// In en, this message translates to:
  /// **'Clear audio. Stops the audio that plays. Ctrl+Z plays the track again from the start.'**
  String get clearAudioTip;

  /// No description provided for @clearMsgTip.
  ///
  /// In en, this message translates to:
  /// **'Clear Stage message. Takes the message off the Stage screen. Ctrl+Z restores it.'**
  String get clearMsgTip;

  /// No description provided for @clearSlideTip.
  ///
  /// In en, this message translates to:
  /// **'Clear slide. Takes the slide off the screens. The background and the music stay. Next shows the same slide again.'**
  String get clearSlideTip;

  /// No description provided for @monitorOpenWindowTip.
  ///
  /// In en, this message translates to:
  /// **'Open {name} in a window. Shows a live view of {name} in its own window. The screens do not change.'**
  String monitorOpenWindowTip(String name);

  /// No description provided for @openDetailsTip.
  ///
  /// In en, this message translates to:
  /// **'View details. Opens the details of this screen. The screens do not change.'**
  String get openDetailsTip;

  /// No description provided for @liveStageTimerTip.
  ///
  /// In en, this message translates to:
  /// **'Stage timer. Opens the Stage timer panel. Nothing starts until you start the timer.'**
  String get liveStageTimerTip;

  /// No description provided for @liveScreenShowTip.
  ///
  /// In en, this message translates to:
  /// **'Show current picture on {screen}. Shows the live picture again on {screen}. Hide picture on {screen} takes it off again.'**
  String liveScreenShowTip(String screen);

  /// No description provided for @liveScreenHideTip.
  ///
  /// In en, this message translates to:
  /// **'Hide picture on {screen}. Hides the picture on {screen}. Show current picture on {screen} shows it again.'**
  String liveScreenHideTip(String screen);

  /// No description provided for @settingsTip.
  ///
  /// In en, this message translates to:
  /// **'Settings. Opens the settings. The screens do not change.'**
  String get settingsTip;

  /// No description provided for @deckStopTip.
  ///
  /// In en, this message translates to:
  /// **'Disable slide remote. Stops the clicker from moving the slides. The slide on air stays.'**
  String get deckStopTip;

  /// No description provided for @deckEnableTip.
  ///
  /// In en, this message translates to:
  /// **'Enable slide remote. Page Up and Page Down on your clicker then move the slides. It works until you leave this card.'**
  String get deckEnableTip;

  /// No description provided for @phoneShowTip.
  ///
  /// In en, this message translates to:
  /// **'Show QR code and link. Shows the code that connects a phone or tablet as a remote. The screens do not change.'**
  String get phoneShowTip;

  /// No description provided for @phoneLocalOnlyTip.
  ///
  /// In en, this message translates to:
  /// **'Use local network. Makes a new code that works only on this network. The screens do not change.'**
  String get phoneLocalOnlyTip;

  /// No description provided for @phoneStopTip.
  ///
  /// In en, this message translates to:
  /// **'Disconnect phone. Stops the phone from moving the slides. You can pair it again.'**
  String get phoneStopTip;

  /// No description provided for @phoneHideTip.
  ///
  /// In en, this message translates to:
  /// **'Hide QR code. Hides the code in this panel. The link stays valid.'**
  String get phoneHideTip;

  /// No description provided for @phoneCancelTip.
  ///
  /// In en, this message translates to:
  /// **'Cancel. Closes the code and stops the pairing. The link no longer works.'**
  String get phoneCancelTip;

  /// No description provided for @phonePairTip.
  ///
  /// In en, this message translates to:
  /// **'Pair phone or tablet. Shows a code that connects a phone or tablet as a remote. The screens do not change.'**
  String get phonePairTip;

  /// No description provided for @phoneHideDialogTip.
  ///
  /// In en, this message translates to:
  /// **'Hide QR code. Closes this window. The screens do not change.'**
  String get phoneHideDialogTip;

  /// No description provided for @phoneCopyTip.
  ///
  /// In en, this message translates to:
  /// **'Copy link. Puts the link on the clipboard. Nothing else changes.'**
  String get phoneCopyTip;

  /// No description provided for @phoneCopiedTip.
  ///
  /// In en, this message translates to:
  /// **'Link copied. The link is on the clipboard. Select it again to copy it once more.'**
  String get phoneCopiedTip;

  /// No description provided for @graphicCloseTip.
  ///
  /// In en, this message translates to:
  /// **'Close. Closes the graphic editor without saving. The screens do not change.'**
  String get graphicCloseTip;

  /// No description provided for @graphicWrapTip.
  ///
  /// In en, this message translates to:
  /// **'Split into two lines. Moves the words after the middle space into the second field. Nothing is saved until you select Save draft.'**
  String get graphicWrapTip;

  /// No description provided for @graphicDurationUndoTip.
  ///
  /// In en, this message translates to:
  /// **'Return to duration options. Closes the custom time and shows the duration options again. The number you typed is not used.'**
  String get graphicDurationUndoTip;

  /// No description provided for @graphicKeepTip.
  ///
  /// In en, this message translates to:
  /// **'Save draft. Saves the graphic in Live tools. The screens do not change.'**
  String get graphicKeepTip;

  /// No description provided for @graphicOnTip.
  ///
  /// In en, this message translates to:
  /// **'Show on {name}. Shows this graphic on {name} now. Select Hide this graphic to remove it.'**
  String graphicOnTip(String name);

  /// No description provided for @graphicPrepareTip.
  ///
  /// In en, this message translates to:
  /// **'Prepare sermon point. Opens the graphic editor. The screens do not change.'**
  String get graphicPrepareTip;

  /// No description provided for @laptopStageOnTip.
  ///
  /// In en, this message translates to:
  /// **'Show the code on Stage. Replaces the Stage message with the laptop page and code. The other screens do not change.'**
  String get laptopStageOnTip;

  /// No description provided for @laptopStageOffTip.
  ///
  /// In en, this message translates to:
  /// **'Remove the code from Stage. Takes the code off the Stage screen. The other screens do not change.'**
  String get laptopStageOffTip;

  /// No description provided for @laptopDisconnectBtnTip.
  ///
  /// In en, this message translates to:
  /// **'Disconnect laptop. Ends the connection with the speaker laptop. The speaker can connect again with the same code.'**
  String get laptopDisconnectBtnTip;

  /// No description provided for @boothAccessTip.
  ///
  /// In en, this message translates to:
  /// **'Booth access. Opens the booth access settings, where the laptop code comes from. The screens do not change.'**
  String get boothAccessTip;

  /// No description provided for @liveMediaAddEndTip.
  ///
  /// In en, this message translates to:
  /// **'Add at end. Adds the file as a card at the end of the rundown. The screens do not change.'**
  String get liveMediaAddEndTip;

  /// No description provided for @liveMediaAddAfterTip.
  ///
  /// In en, this message translates to:
  /// **'Add after {name}. Adds the file as a card after {name} in the rundown. The screens do not change.'**
  String liveMediaAddAfterTip(String name);

  /// No description provided for @liveMediaChooseTip.
  ///
  /// In en, this message translates to:
  /// **'Choose file… Opens a window to pick a picture or video. Nothing is added until you add it.'**
  String get liveMediaChooseTip;

  /// No description provided for @liveMediaPasteTip.
  ///
  /// In en, this message translates to:
  /// **'Paste file path. Takes the file path from the clipboard and prepares that file. Nothing is added until you add it.'**
  String get liveMediaPasteTip;

  /// No description provided for @clipRetryTip.
  ///
  /// In en, this message translates to:
  /// **'Retry preview. Loads the preview again. The screens do not change.'**
  String get clipRetryTip;

  /// No description provided for @copyContentTip.
  ///
  /// In en, this message translates to:
  /// **'Copy text. Puts the text on the clipboard. Nothing else changes.'**
  String get copyContentTip;

  /// No description provided for @previewCardTip.
  ///
  /// In en, this message translates to:
  /// **'Preview. Shows this card in the slide list. The screens do not change.'**
  String get previewCardTip;

  /// No description provided for @liveBackgroundTip.
  ///
  /// In en, this message translates to:
  /// **'Background. Opens all backgrounds beside the slides of this card. Press again to close. The screens do not change.'**
  String get liveBackgroundTip;

  /// No description provided for @liveApplySavedTip.
  ///
  /// In en, this message translates to:
  /// **'Apply to Live. Shows this slide again with the saved changes. To undo this, select the previous background or appearance again.'**
  String get liveApplySavedTip;

  /// No description provided for @versesTitle.
  ///
  /// In en, this message translates to:
  /// **'Verses'**
  String get versesTitle;

  /// No description provided for @versesTip.
  ///
  /// In en, this message translates to:
  /// **'Verses. Opens Bible verses beside the slides of this presentation. Press again to close. The screens do not change.'**
  String get versesTip;

  /// No description provided for @verseFind.
  ///
  /// In en, this message translates to:
  /// **'Find a verse'**
  String get verseFind;

  /// No description provided for @verseFindHint.
  ///
  /// In en, this message translates to:
  /// **'Find a verse, for example john 3 16'**
  String get verseFindHint;

  /// No description provided for @versesInFile.
  ///
  /// In en, this message translates to:
  /// **'Written in this file'**
  String get versesInFile;

  /// No description provided for @versesInRundown.
  ///
  /// In en, this message translates to:
  /// **'Already in this segment'**
  String get versesInRundown;

  /// No description provided for @versesEmpty.
  ///
  /// In en, this message translates to:
  /// **'This file does not name a verse. Type a verse or some of its words above.'**
  String get versesEmpty;

  /// No description provided for @versePrepare.
  ///
  /// In en, this message translates to:
  /// **'Prepare this verse'**
  String get versePrepare;

  /// No description provided for @versePrepareTip.
  ///
  /// In en, this message translates to:
  /// **'Prepare this verse. The verse goes on the screens when you press Space. The screens do not change now.'**
  String get versePrepareTip;

  /// No description provided for @verseRowTip.
  ///
  /// In en, this message translates to:
  /// **'Click to show this verse. Right-click to prepare it. After this verse, Space shows the slide of the presentation again.'**
  String get verseRowTip;

  /// No description provided for @returnHere.
  ///
  /// In en, this message translates to:
  /// **'Return here'**
  String get returnHere;

  /// No description provided for @liveCardAppearanceTip.
  ///
  /// In en, this message translates to:
  /// **'Card appearance. Opens the appearance settings of this card. The screens do not change.'**
  String get liveCardAppearanceTip;

  /// No description provided for @inspectorItemTip.
  ///
  /// In en, this message translates to:
  /// **'Card details. Opens the details of this card. The screens do not change.'**
  String get inspectorItemTip;

  /// No description provided for @orderForServiceTip.
  ///
  /// In en, this message translates to:
  /// **'Song order. Shows the verses, choruses and repeats on this card. The screens do not change.'**
  String get orderForServiceTip;

  /// No description provided for @cueForNextTip.
  ///
  /// In en, this message translates to:
  /// **'Cue this slide. Space shows this slide next. Select Cancel cue to restore the previous order.'**
  String get cueForNextTip;

  /// No description provided for @cancelCueTip.
  ///
  /// In en, this message translates to:
  /// **'Cancel cue. Removes the cue, so Next follows the rundown order again. The screens do not change.'**
  String get cancelCueTip;

  /// No description provided for @editLyricsAtSlideTip.
  ///
  /// In en, this message translates to:
  /// **'Edit lyrics. Opens the song editor at this slide. The screens do not change.'**
  String get editLyricsAtSlideTip;

  /// No description provided for @insertSlideAfterTip.
  ///
  /// In en, this message translates to:
  /// **'Insert slide after this one. Opens the song editor to write a new slide after this one. The screens do not change.'**
  String get insertSlideAfterTip;

  /// No description provided for @liveAddSongTip.
  ///
  /// In en, this message translates to:
  /// **'Add song. Opens a list to pick a song for this segment. Nothing is added until you pick one.'**
  String get liveAddSongTip;

  /// No description provided for @liveAddTextTip.
  ///
  /// In en, this message translates to:
  /// **'Add text. Opens a panel to add a text card to this segment. Nothing is added until you confirm it.'**
  String get liveAddTextTip;

  /// No description provided for @libraryAddContentTip.
  ///
  /// In en, this message translates to:
  /// **'Add content. Opens a panel to pick content from the library for this segment. Nothing is added until you pick one.'**
  String get libraryAddContentTip;

  /// No description provided for @collapseSegmentTip.
  ///
  /// In en, this message translates to:
  /// **'Hide segment cards. Folds the cards of this segment in the list. Nothing is removed.'**
  String get collapseSegmentTip;

  /// No description provided for @expandSegmentTip.
  ///
  /// In en, this message translates to:
  /// **'Show segment cards. Unfolds the cards of this segment in the list. The screens do not change.'**
  String get expandSegmentTip;

  /// No description provided for @runOmitTip.
  ///
  /// In en, this message translates to:
  /// **'Skip this segment. Skips every card of this segment in this service. You can restore it.'**
  String get runOmitTip;

  /// No description provided for @runOmitCardTip.
  ///
  /// In en, this message translates to:
  /// **'Skip this card. Skips this card in this service. You can restore it.'**
  String get runOmitCardTip;

  /// No description provided for @runOmitVideoTip.
  ///
  /// In en, this message translates to:
  /// **'Skip this video. Skips this video in this service. You can restore it.'**
  String get runOmitVideoTip;

  /// No description provided for @runRestoreTip.
  ///
  /// In en, this message translates to:
  /// **'Restore segment. Makes the skipped cards playable again in this service. The rundown does not change.'**
  String get runRestoreTip;

  /// No description provided for @runRestoreCardTip.
  ///
  /// In en, this message translates to:
  /// **'Restore card. Makes this card playable again in this service. The rundown does not change.'**
  String get runRestoreCardTip;

  /// No description provided for @backToLiveTip.
  ///
  /// In en, this message translates to:
  /// **'Back to Live. Leaves practice and returns to Live. The real screens stay as they are.'**
  String get backToLiveTip;

  /// No description provided for @practiceAgainTip.
  ///
  /// In en, this message translates to:
  /// **'Restart this exercise. Starts this exercise again from the beginning. The real screens do not change.'**
  String get practiceAgainTip;

  /// No description provided for @practiceNextTip.
  ///
  /// In en, this message translates to:
  /// **'Next exercise. Opens the next exercise. The real screens do not change.'**
  String get practiceNextTip;

  /// No description provided for @practiceCloseTip.
  ///
  /// In en, this message translates to:
  /// **'Close practice. Leaves practice and returns to Live. The real screens do not change.'**
  String get practiceCloseTip;

  /// No description provided for @frReturnSetupTip.
  ///
  /// In en, this message translates to:
  /// **'Back to setup. Leaves practice and returns to the setup steps. The real screens do not change.'**
  String get frReturnSetupTip;

  /// No description provided for @practiceSearchTip.
  ///
  /// In en, this message translates to:
  /// **'Search. Opens the search for songs and readings. The real screens do not change.'**
  String get practiceSearchTip;

  /// No description provided for @practiceApplyTip.
  ///
  /// In en, this message translates to:
  /// **'Apply. Marks this step as done. This is practice, so no real layout changes.'**
  String get practiceApplyTip;

  /// No description provided for @recoveryOfferTip.
  ///
  /// In en, this message translates to:
  /// **'Resume session. Opens a review of where the last session stopped. The screens do not change.'**
  String get recoveryOfferTip;

  /// No description provided for @recoveryDismissTip.
  ///
  /// In en, this message translates to:
  /// **'Dismiss. Hides the offer to resume the last session. The screens do not change.'**
  String get recoveryDismissTip;

  /// No description provided for @recoveryHideTip.
  ///
  /// In en, this message translates to:
  /// **'{name}. Hides the content on this screen, as it was in the last session. You can show it again.'**
  String recoveryHideTip(String name);

  /// No description provided for @recoveryCloseTip.
  ///
  /// In en, this message translates to:
  /// **'Close. Closes this review. The offer to resume stays.'**
  String get recoveryCloseTip;

  /// No description provided for @recoveryEditTip.
  ///
  /// In en, this message translates to:
  /// **'Edit rundown. Opens the rundown in Edit at the last card. The screens do not change.'**
  String get recoveryEditTip;

  /// No description provided for @recoveryPrepTip.
  ///
  /// In en, this message translates to:
  /// **'Cue this slide. Makes the last slide the next one. The screens do not change until you press Space.'**
  String get recoveryPrepTip;

  /// No description provided for @scriptureFormatTip.
  ///
  /// In en, this message translates to:
  /// **'Verse format. Opens the choices for verse numbers and the translation name. The screens do not change.'**
  String get scriptureFormatTip;

  /// No description provided for @backToEditSearchTip.
  ///
  /// In en, this message translates to:
  /// **'Back to rundown. Closes the search. The rundown does not change.'**
  String get backToEditSearchTip;

  /// No description provided for @bibleSearchTip.
  ///
  /// In en, this message translates to:
  /// **'Find Scripture. Shows only Bible verses and passages in the results. Select it again to show everything.'**
  String get bibleSearchTip;

  /// No description provided for @paletteGoTip.
  ///
  /// In en, this message translates to:
  /// **'{name}. Opens it in Edit. The screens do not change.'**
  String paletteGoTip(String name);

  /// No description provided for @biblesReloadTip.
  ///
  /// In en, this message translates to:
  /// **'Reload Bibles. Loads the list of Bibles again. Nothing else changes.'**
  String get biblesReloadTip;

  /// No description provided for @bibleSeeResultsTip.
  ///
  /// In en, this message translates to:
  /// **'Back to results. Closes the preview and shows the results again. Nothing is added.'**
  String get bibleSeeResultsTip;

  /// No description provided for @biblePreviewTip.
  ///
  /// In en, this message translates to:
  /// **'Preview slides. Shows the slides that this verse makes. Nothing is added and the screens do not change.'**
  String get biblePreviewTip;

  /// No description provided for @bibleResultsTip.
  ///
  /// In en, this message translates to:
  /// **'Results. Returns to the search results. Nothing is added.'**
  String get bibleResultsTip;

  /// No description provided for @bibleSplitAutoTip.
  ///
  /// In en, this message translates to:
  /// **'Fit to screens. Lets the app choose how many slides the verse needs. The preview updates.'**
  String get bibleSplitAutoTip;

  /// No description provided for @bibleSplitPartsTip.
  ///
  /// In en, this message translates to:
  /// **'{parts}. Splits the verse into {parts} slides. The preview updates.'**
  String bibleSplitPartsTip(int parts);

  /// No description provided for @addScriptureTip.
  ///
  /// In en, this message translates to:
  /// **'Add and cue. Adds the verse to the open rundown and cues it as next. The screens do not change until you press Space.'**
  String get addScriptureTip;

  /// No description provided for @editAddToSegmentTip.
  ///
  /// In en, this message translates to:
  /// **'Add to {segment}. Adds the verse to {segment} in the rundown. The screens do not change.'**
  String editAddToSegmentTip(String segment);

  /// No description provided for @paletteViewCardTip.
  ///
  /// In en, this message translates to:
  /// **'View card. Shows the slides of this card. The next cue does not change.'**
  String get paletteViewCardTip;

  /// No description provided for @openCardInEditTip.
  ///
  /// In en, this message translates to:
  /// **'Open in Edit · {title}. Opens this card in Edit. The screens do not change.'**
  String openCardInEditTip(String title);

  /// No description provided for @searchIconTip.
  ///
  /// In en, this message translates to:
  /// **'Search. Finds content, menus and actions. The screens do not change.'**
  String get searchIconTip;

  /// No description provided for @searchAllTip.
  ///
  /// In en, this message translates to:
  /// **'Search all. Finds content, menus and actions everywhere. The screens do not change.'**
  String get searchAllTip;

  /// No description provided for @backToEditSongTip.
  ///
  /// In en, this message translates to:
  /// **'Back to rundown. Closes the song editor. Your edits are saved.'**
  String get backToEditSongTip;

  /// No description provided for @endLiveBtnTip.
  ///
  /// In en, this message translates to:
  /// **'End Live. Clears the screens and stops audio and the Stage timer. It asks first, and rundown progress stays saved.'**
  String get endLiveBtnTip;

  /// No description provided for @startOverBtnTip.
  ///
  /// In en, this message translates to:
  /// **'Start again. Resets timers and progress, restores skipped cards and clears the Stage message. The slide on air stays.'**
  String get startOverBtnTip;

  /// No description provided for @rundownOpenTip.
  ///
  /// In en, this message translates to:
  /// **'{name}. Opens this rundown in Live. The screens do not change.'**
  String rundownOpenTip(String name);

  /// No description provided for @runReturnTip.
  ///
  /// In en, this message translates to:
  /// **'Back to service timing. Returns to the overview of the service timing. Nothing changes.'**
  String get runReturnTip;

  /// No description provided for @runPrepareTip.
  ///
  /// In en, this message translates to:
  /// **'Cue for Space. Cues this card and closes the timing panel. The screens do not change until you press Space.'**
  String get runPrepareTip;

  /// No description provided for @runTakeTip.
  ///
  /// In en, this message translates to:
  /// **'Show {name} now. Replaces what is on air with {name} at once. To return, select the earlier card.'**
  String runTakeTip(String name);

  /// No description provided for @runApplyTip.
  ///
  /// In en, this message translates to:
  /// **'Set time left. Sets the time left for this card to the minutes you typed. Only the estimate changes. Playback and timers stay the same.'**
  String get runApplyTip;

  /// No description provided for @runScheduleTip.
  ///
  /// In en, this message translates to:
  /// **'Plan card durations. Opens the rundown so you can set a duration for each card. The screens do not change.'**
  String get runScheduleTip;

  /// No description provided for @runExtendTip.
  ///
  /// In en, this message translates to:
  /// **'Add 15 min. Adds 15 minutes to the estimate for this card. Playback and timers stay the same.'**
  String get runExtendTip;

  /// No description provided for @runUpdateTip.
  ///
  /// In en, this message translates to:
  /// **'Update estimate. Opens a field to type the minutes left for this card. Nothing changes until you select Set time left.'**
  String get runUpdateTip;

  /// No description provided for @runClearTip.
  ///
  /// In en, this message translates to:
  /// **'Remove estimate. Removes your estimate for this card. Playback and timers stay the same.'**
  String get runClearTip;

  /// No description provided for @runResetTip.
  ///
  /// In en, this message translates to:
  /// **'Use planned duration. Uses the duration from the rundown for this card again. Playback and timers stay the same.'**
  String get runResetTip;

  /// No description provided for @runGoCardTip.
  ///
  /// In en, this message translates to:
  /// **'Skip playing video… Opens a check of the next card. Nothing changes on the screens until you show the card.'**
  String get runGoCardTip;

  /// No description provided for @runGoNextTip.
  ///
  /// In en, this message translates to:
  /// **'End this segment… Opens a check of the first card after this segment. Nothing changes on the screens until you show the card.'**
  String get runGoNextTip;

  /// No description provided for @copySlideTextTip.
  ///
  /// In en, this message translates to:
  /// **'Copy slide text. Puts the text of the slide or the selected slides on the clipboard. The slides do not change.'**
  String get copySlideTextTip;

  /// No description provided for @deselectSlideTip.
  ///
  /// In en, this message translates to:
  /// **'Deselect slide. Removes this slide from your selection. The slide does not change.'**
  String get deselectSlideTip;

  /// No description provided for @selectSlideTip.
  ///
  /// In en, this message translates to:
  /// **'Select slide. Adds this slide to your selection. The slide does not change.'**
  String get selectSlideTip;

  /// No description provided for @selectAllSlidesTip.
  ///
  /// In en, this message translates to:
  /// **'Select all slides. Selects every slide in this list. The slides do not change.'**
  String get selectAllSlidesTip;

  /// No description provided for @cardSelectNoneTip.
  ///
  /// In en, this message translates to:
  /// **'Deselect all. Clears your selection. The slides do not change.'**
  String get cardSelectNoneTip;

  /// No description provided for @rdOpenCardTip.
  ///
  /// In en, this message translates to:
  /// **'Open card. Opens the card that still needs content in Edit. The screens do not change.'**
  String get rdOpenCardTip;

  /// No description provided for @rdOpenCardViewTip.
  ///
  /// In en, this message translates to:
  /// **'Open card. Shows this card in the slide list. The screens do not change.'**
  String get rdOpenCardViewTip;

  /// No description provided for @rdOpenLiveTip.
  ///
  /// In en, this message translates to:
  /// **'Open in Live. Opens this rundown in Live. The screens do not change.'**
  String get rdOpenLiveTip;

  /// No description provided for @rdInEditTip.
  ///
  /// In en, this message translates to:
  /// **'Edit rundown. Opens this rundown in Edit to add cards. The screens do not change.'**
  String get rdInEditTip;

  /// No description provided for @tileSizeTip.
  ///
  /// In en, this message translates to:
  /// **'Slide preview size. Select the size of the slides in the center panel. The screens do not change.'**
  String get tileSizeTip;

  /// No description provided for @tileFitTip.
  ///
  /// In en, this message translates to:
  /// **'Fit to panel. Shows all slides in the center panel with the largest possible text. The screens do not change.'**
  String get tileFitTip;

  /// No description provided for @tileSmallTip.
  ///
  /// In en, this message translates to:
  /// **'Small previews. Shows small slides in the center panel. The screens do not change.'**
  String get tileSmallTip;

  /// No description provided for @tileMediumTip.
  ///
  /// In en, this message translates to:
  /// **'Medium previews. Shows medium slides in the center panel. The screens do not change.'**
  String get tileMediumTip;

  /// No description provided for @tileLargeTip.
  ///
  /// In en, this message translates to:
  /// **'Large previews. Shows large slides in the center panel. The screens do not change.'**
  String get tileLargeTip;

  /// No description provided for @livePrepareNextTip.
  ///
  /// In en, this message translates to:
  /// **'Cue this card. Space shows this card next. Select Cancel cue to restore the previous order.'**
  String get livePrepareNextTip;

  /// No description provided for @livePrepareSlideTip.
  ///
  /// In en, this message translates to:
  /// **'Cue from slide {n}. Space starts the song at slide {n}. Select Cancel cue to restore the previous order.'**
  String livePrepareSlideTip(int n);

  /// No description provided for @clipNewFileLiveTip.
  ///
  /// In en, this message translates to:
  /// **'Show new file live. Replaces the file now playing on the screens with the saved file. The file now playing stops.'**
  String get clipNewFileLiveTip;

  /// No description provided for @clipPlaySavedTip.
  ///
  /// In en, this message translates to:
  /// **'Show new version live. Plays the file with its saved start, end and volume. The version now playing stops.'**
  String get clipPlaySavedTip;

  /// No description provided for @liveStartTip.
  ///
  /// In en, this message translates to:
  /// **'Start. Shows the indicated cue on the screens. Clear all takes it off.'**
  String get liveStartTip;

  /// No description provided for @liveAdvanceTip.
  ///
  /// In en, this message translates to:
  /// **'Next. Shows the next slide on the screens. To return, select an earlier slide.'**
  String get liveAdvanceTip;

  /// No description provided for @liveRestoreTip.
  ///
  /// In en, this message translates to:
  /// **'Show again. Shows the same slide on the screens again and does not go to the next one. Clear all takes it off.'**
  String get liveRestoreTip;

  /// No description provided for @liveEditNextTip.
  ///
  /// In en, this message translates to:
  /// **'Advance Live ({key}). Shows the next slide on the screens while you stay in Edit. Clear all takes it off.'**
  String liveEditNextTip(String key);

  /// No description provided for @segControlTip.
  ///
  /// In en, this message translates to:
  /// **'Segment controls. Opens the choices for the countdown, music, logo and background of this segment. The screens do not change until you choose one.'**
  String get segControlTip;

  /// No description provided for @segPauseTimerTip.
  ///
  /// In en, this message translates to:
  /// **'Pause countdown. Holds the countdown on the screens at its time. Resume countdown runs it again.'**
  String get segPauseTimerTip;

  /// No description provided for @segResumeTimerTip.
  ///
  /// In en, this message translates to:
  /// **'Resume countdown. Runs the countdown again from where it stopped. Pause countdown holds it again.'**
  String get segResumeTimerTip;

  /// No description provided for @segClockRecheckTip.
  ///
  /// In en, this message translates to:
  /// **'Use the booth clock again. Sets the countdown again from the booth computer clock. The screens show the new time.'**
  String get segClockRecheckTip;

  /// No description provided for @segRestartTimerTip.
  ///
  /// In en, this message translates to:
  /// **'Restart countdown. Sets the countdown back to its full time on the screens. The time that was left is not kept.'**
  String get segRestartTimerTip;

  /// No description provided for @segShowTimerTip.
  ///
  /// In en, this message translates to:
  /// **'Show countdown. Shows the hidden countdown on the screens again. Hide countdown hides it.'**
  String get segShowTimerTip;

  /// No description provided for @segHideTimerTip.
  ///
  /// In en, this message translates to:
  /// **'Hide countdown. Takes the countdown off the screens. Show countdown shows it again.'**
  String get segHideTimerTip;

  /// No description provided for @segEndTimerTip.
  ///
  /// In en, this message translates to:
  /// **'Stop countdown. Stops the countdown and takes it off the screens. Restart countdown starts it again.'**
  String get segEndTimerTip;

  /// No description provided for @segStopMusicTip.
  ///
  /// In en, this message translates to:
  /// **'Stop music. Stops the music of this segment. Play music starts it again.'**
  String get segStopMusicTip;

  /// No description provided for @segPlayMusicTip.
  ///
  /// In en, this message translates to:
  /// **'Play music. Plays the music saved for this segment. Stop music stops it.'**
  String get segPlayMusicTip;

  /// No description provided for @segPreviousTrackTip.
  ///
  /// In en, this message translates to:
  /// **'Previous track. Plays the track before this one. Next track plays the one after.'**
  String get segPreviousTrackTip;

  /// No description provided for @segNextTrackTip.
  ///
  /// In en, this message translates to:
  /// **'Next track. Plays the next track of the segment music. Previous track plays the earlier track again.'**
  String get segNextTrackTip;

  /// No description provided for @segHideLogoTip.
  ///
  /// In en, this message translates to:
  /// **'Hide logo. Takes the logo off the screens. Show logo shows it again.'**
  String get segHideLogoTip;

  /// No description provided for @segShowLogoTip.
  ///
  /// In en, this message translates to:
  /// **'Show logo. Puts the segment logo on the screens. Hide logo takes it off.'**
  String get segShowLogoTip;

  /// No description provided for @segHideBackgroundTip.
  ///
  /// In en, this message translates to:
  /// **'Hide segment background. Takes the segment background off the screens. Show segment background shows it again.'**
  String get segHideBackgroundTip;

  /// No description provided for @segShowBackgroundTip.
  ///
  /// In en, this message translates to:
  /// **'Show segment background. Puts the segment background on the screens. Hide segment background takes it off.'**
  String get segShowBackgroundTip;

  /// No description provided for @stageTimerStartTip.
  ///
  /// In en, this message translates to:
  /// **'Start timer. Starts a countdown on the Stage screen. End timer stops it.'**
  String get stageTimerStartTip;

  /// No description provided for @stageTimerPauseTip.
  ///
  /// In en, this message translates to:
  /// **'Pause. Holds the Stage timer at its time. Resume runs it again.'**
  String get stageTimerPauseTip;

  /// No description provided for @stageTimerResumeTip.
  ///
  /// In en, this message translates to:
  /// **'Resume. Runs the Stage timer again from where it stopped. Pause holds it again.'**
  String get stageTimerResumeTip;

  /// No description provided for @stageTimerEndTip.
  ///
  /// In en, this message translates to:
  /// **'End timer. Stops the Stage timer and takes it off the Stage screen. Ctrl+Z restores it.'**
  String get stageTimerEndTip;

  /// No description provided for @liveToolsTip.
  ///
  /// In en, this message translates to:
  /// **'Live tools. Opens the list of Live tools. The screens do not change.'**
  String get liveToolsTip;

  /// No description provided for @liveMediaToolTip.
  ///
  /// In en, this message translates to:
  /// **'Prepare media. Opens the panel to add a picture or video to the rundown. The screens do not change.'**
  String get liveMediaToolTip;

  /// No description provided for @propsToolTip.
  ///
  /// In en, this message translates to:
  /// **'Speaker name or sermon point. Opens a preview of the graphic. Select Show to display it on the selected screen.'**
  String get propsToolTip;

  /// No description provided for @liveAudioTip.
  ///
  /// In en, this message translates to:
  /// **'Audio. Opens the panel to play music. Nothing plays until you choose to play.'**
  String get liveAudioTip;

  /// No description provided for @liveAudioNowTip.
  ///
  /// In en, this message translates to:
  /// **'Audio · {name}. Opens the audio panel. The sound does not change.'**
  String liveAudioNowTip(String name);

  /// No description provided for @moreMessagesTip.
  ///
  /// In en, this message translates to:
  /// **'More messages. Opens more ready-made Stage messages. The Stage message does not change until you select one.'**
  String get moreMessagesTip;

  /// No description provided for @stageChipTip.
  ///
  /// In en, this message translates to:
  /// **'{message}. Shows this message on the Stage screen in place of the current one. Clear Stage message takes it off.'**
  String stageChipTip(String message);

  /// No description provided for @liveToolCloseTip.
  ///
  /// In en, this message translates to:
  /// **'Close. Closes this tool panel. What is on the screens stays.'**
  String get liveToolCloseTip;

  /// No description provided for @presetApplyTip.
  ///
  /// In en, this message translates to:
  /// **'Apply {name} until the next card. Gives every screen this display preset now. Ctrl+Z restores the previous display preset.'**
  String presetApplyTip(String name);

  /// No description provided for @presetPreviewTip.
  ///
  /// In en, this message translates to:
  /// **'Preview {name}. Shows this display preset in the preview. The screens do not change.'**
  String presetPreviewTip(String name);

  /// No description provided for @previewLookTip.
  ///
  /// In en, this message translates to:
  /// **'Preview. Shows this display preset in the preview. The screens do not change.'**
  String get previewLookTip;

  /// No description provided for @stageLayoutMenuTip.
  ///
  /// In en, this message translates to:
  /// **'Change Stage layout. Opens the Stage layouts for this output. The screens do not change until you choose one.'**
  String get stageLayoutMenuTip;

  /// No description provided for @stageFollowsBtnTip.
  ///
  /// In en, this message translates to:
  /// **'Follow preset. Gives this Stage output the layout of the preset now. Choose a layout to change it again.'**
  String get stageFollowsBtnTip;

  /// No description provided for @stageLayoutPickTip.
  ///
  /// In en, this message translates to:
  /// **'{name}. Puts this layout on this Stage output now. Follow preset returns to the preset layout.'**
  String stageLayoutPickTip(String name);

  /// No description provided for @presetAutoBtnTip.
  ///
  /// In en, this message translates to:
  /// **'Follow card. The screens use the display preset of the live card. Ctrl+Z restores the display preset that you chose.'**
  String get presetAutoBtnTip;

  /// No description provided for @messageShowTip.
  ///
  /// In en, this message translates to:
  /// **'Show. Puts the typed message on the Stage screen in place of the current one. Hide takes it off.'**
  String get messageShowTip;

  /// No description provided for @messageHideTip.
  ///
  /// In en, this message translates to:
  /// **'Hide. Takes the message off the Stage screen. You can show it again.'**
  String get messageHideTip;

  /// No description provided for @timerStartTip.
  ///
  /// In en, this message translates to:
  /// **'Start. Starts the {name} timer on the Stage screen. Pause holds it.'**
  String timerStartTip(String name);

  /// No description provided for @timerPauseTip.
  ///
  /// In en, this message translates to:
  /// **'Pause. Holds the {name} timer at its time. Start runs it again.'**
  String timerPauseTip(String name);

  /// No description provided for @timerResetTip.
  ///
  /// In en, this message translates to:
  /// **'Reset {name}. Sets this timer back to its start. Ctrl+Z restores the time.'**
  String timerResetTip(String name);

  /// No description provided for @timeLeftApplyTip.
  ///
  /// In en, this message translates to:
  /// **'Apply. Sets the time left on the timer to the time you typed. Ctrl+Z restores the old time.'**
  String get timeLeftApplyTip;

  /// No description provided for @nextTrackTip.
  ///
  /// In en, this message translates to:
  /// **'Next track. Plays the next track now. The track playing now stops.'**
  String get nextTrackTip;

  /// No description provided for @audioStopTip.
  ///
  /// In en, this message translates to:
  /// **'Stop. Stops the audio. Ctrl+Z plays the track again from the start.'**
  String get audioStopTip;

  /// No description provided for @chooseMusicTip.
  ///
  /// In en, this message translates to:
  /// **'Select playlist. Lists the available playlists. Music starts only when you select Play.'**
  String get chooseMusicTip;

  /// No description provided for @musicPickTip.
  ///
  /// In en, this message translates to:
  /// **'{name}. Chooses these audio tracks. Nothing plays until you press Play.'**
  String musicPickTip(String name);

  /// No description provided for @audioPlayTip.
  ///
  /// In en, this message translates to:
  /// **'Play. Plays the first track of the chosen audio tracks now. Stop ends it.'**
  String get audioPlayTip;

  /// No description provided for @webAccessConnectTip.
  ///
  /// In en, this message translates to:
  /// **'Connect. Signs in to the booth with this access ID and passcode. The screens do not change.'**
  String get webAccessConnectTip;

  /// No description provided for @webAccessConnectingTip.
  ///
  /// In en, this message translates to:
  /// **'Connecting… Waiting for the booth to answer. The screens do not change.'**
  String get webAccessConnectingTip;

  /// No description provided for @editStageMessageTip.
  ///
  /// In en, this message translates to:
  /// **'Edit message before sending. Puts this message in the text box so you can change it. The Stage message does not change until you select Show.'**
  String get editStageMessageTip;

  /// No description provided for @outputLayoutTip.
  ///
  /// In en, this message translates to:
  /// **'Layout. Opens the layout editor for this card. Nothing changes until you save.'**
  String get outputLayoutTip;

  /// No description provided for @layoutEditCardTip.
  ///
  /// In en, this message translates to:
  /// **'Edit layout. Opens the layout editor for this card. Nothing changes until you save.'**
  String get layoutEditCardTip;

  /// No description provided for @outputLayoutMenuTip.
  ///
  /// In en, this message translates to:
  /// **'Layout. Opens a menu to edit the layout of this card. Nothing changes until you save.'**
  String get outputLayoutMenuTip;

  /// No description provided for @inspectorAppearanceTip.
  ///
  /// In en, this message translates to:
  /// **'Edit layout. Opens a menu to edit the layout of this card or the preset it uses. Nothing changes until you save.'**
  String get inspectorAppearanceTip;

  /// No description provided for @layoutOpenTip.
  ///
  /// In en, this message translates to:
  /// **'Edit this card’s layout. Opens the layout editor for this card only. Nothing changes until you save.'**
  String get layoutOpenTip;

  /// No description provided for @layoutEditPresetTip.
  ///
  /// In en, this message translates to:
  /// **'Edit preset “{name}”. Opens the preset editor. Saving it changes every card that uses this preset.'**
  String layoutEditPresetTip(String name);

  /// No description provided for @retrySaveTip.
  ///
  /// In en, this message translates to:
  /// **'Retry save. Sends your unsaved changes to the booth again. Nothing else changes.'**
  String get retrySaveTip;

  /// No description provided for @useBoothVersionTip.
  ///
  /// In en, this message translates to:
  /// **'Use booth version… Asks first. Then it replaces your changes with the booth version.'**
  String get useBoothVersionTip;

  /// No description provided for @useMyVersionTip.
  ///
  /// In en, this message translates to:
  /// **'Use my version… Asks first, then replaces the booth version with yours. A live presentation changes on the screens at once.'**
  String get useMyVersionTip;

  /// No description provided for @createSongTip.
  ///
  /// In en, this message translates to:
  /// **'Create song. Opens a form for a new song. Nothing is saved until you save the song.'**
  String get createSongTip;

  /// No description provided for @cancelDraftTip.
  ///
  /// In en, this message translates to:
  /// **'Cancel. Discards your draft and shows the saved lyrics again. The screens do not change.'**
  String get cancelDraftTip;

  /// No description provided for @liveLyricsApplyTip.
  ///
  /// In en, this message translates to:
  /// **'Apply to Live. Saves the changes and updates the screens now. To change it back, edit the words again.'**
  String get liveLyricsApplyTip;

  /// No description provided for @liveLyricsSaveTip.
  ///
  /// In en, this message translates to:
  /// **'Save changes. Saves the changes to the song. The screens do not change.'**
  String get liveLyricsSaveTip;

  /// No description provided for @keepChangeTip.
  ///
  /// In en, this message translates to:
  /// **'Keep my change. Saves your edit as you typed it. The song keeps the new words.'**
  String get keepChangeTip;

  /// No description provided for @putBackTip.
  ///
  /// In en, this message translates to:
  /// **'Restore original words. Restores the old words in the lyrics. Your edit to those words is lost.'**
  String get putBackTip;

  /// No description provided for @acceptSuggestionTip.
  ///
  /// In en, this message translates to:
  /// **'Accept. Replaces the underlined word with the suggestion. Undo correction restores the old word.'**
  String get acceptSuggestionTip;

  /// No description provided for @keepTypedTip.
  ///
  /// In en, this message translates to:
  /// **'Keep as typed. Keeps your spelling and stops the suggestion for this word. The lyrics do not change.'**
  String get keepTypedTip;

  /// No description provided for @undoSpellingTip.
  ///
  /// In en, this message translates to:
  /// **'Undo correction. Restores the word that was there before. This word is not corrected again.'**
  String get undoSpellingTip;

  /// No description provided for @jumpSlideTip.
  ///
  /// In en, this message translates to:
  /// **'slide {n}. Shows slide {n} in the editor. The words do not change.'**
  String jumpSlideTip(int n);

  /// No description provided for @checkSlideBreaksTip.
  ///
  /// In en, this message translates to:
  /// **'Check slide breaks. Checks where the lyrics split into slides. It shows proposals first, and you choose which to accept.'**
  String get checkSlideBreaksTip;

  /// No description provided for @addTranslationTip.
  ///
  /// In en, this message translates to:
  /// **'Add translation. Opens the languages panel for this song. The screens do not change.'**
  String get addTranslationTip;

  /// No description provided for @lyricReviewCloseTip.
  ///
  /// In en, this message translates to:
  /// **'Close review. Hides this result. The lyrics do not change.'**
  String get lyricReviewCloseTip;

  /// No description provided for @closeLyricsTip.
  ///
  /// In en, this message translates to:
  /// **'Close. Closes the editor. It saves your words, or asks before it discards them.'**
  String get closeLyricsTip;

  /// No description provided for @useBoothLyricsTip.
  ///
  /// In en, this message translates to:
  /// **'Use booth version… Loads the booth version of these lyrics. Asks first when you have unsaved words.'**
  String get useBoothLyricsTip;

  /// No description provided for @insertSlideTip.
  ///
  /// In en, this message translates to:
  /// **'Insert slide. Adds a new slide with these words after the current slide. The screens do not change.'**
  String get insertSlideTip;

  /// No description provided for @addRundownTip.
  ///
  /// In en, this message translates to:
  /// **'Add rundown. Opens a form to start an empty rundown or use a template. Nothing is created until you select Create rundown.'**
  String get addRundownTip;

  /// No description provided for @addTemplateTip.
  ///
  /// In en, this message translates to:
  /// **'Add template. Opens a form for a new template. Nothing is created until you select Create template.'**
  String get addTemplateTip;

  /// No description provided for @templateDetailsTip.
  ///
  /// In en, this message translates to:
  /// **'Template details. Opens the name and card durations of this template. Nothing changes until you save.'**
  String get templateDetailsTip;

  /// No description provided for @serviceDetailsTip.
  ///
  /// In en, this message translates to:
  /// **'Service details. Opens the name, date and times of this rundown. Nothing changes until you save.'**
  String get serviceDetailsTip;

  /// No description provided for @skipDurationTip.
  ///
  /// In en, this message translates to:
  /// **'Discard this duration. Drops your duration for a card that was removed or locked. The saved rundown does not change.'**
  String get skipDurationTip;

  /// No description provided for @dayBackTip.
  ///
  /// In en, this message translates to:
  /// **'Previous day. Moves the date back by one day. Nothing is saved until you save the form.'**
  String get dayBackTip;

  /// No description provided for @dayNextTip.
  ///
  /// In en, this message translates to:
  /// **'Next day. Moves the date forward by one day. Nothing is saved until you save the form.'**
  String get dayNextTip;

  /// No description provided for @saveDurationsTip.
  ///
  /// In en, this message translates to:
  /// **'Save durations. Saves the planned time of each card. You can change the times again later.'**
  String get saveDurationsTip;

  /// No description provided for @saveDetailsTip.
  ///
  /// In en, this message translates to:
  /// **'Save changes. Saves the details of this rundown or template. You can change them again later.'**
  String get saveDetailsTip;

  /// No description provided for @createTemplateTip.
  ///
  /// In en, this message translates to:
  /// **'Create template. Saves a new template. No rundown changes.'**
  String get createTemplateTip;

  /// No description provided for @createRundownTip.
  ///
  /// In en, this message translates to:
  /// **'Create rundown. Saves a new rundown. The screens do not change.'**
  String get createRundownTip;

  /// No description provided for @stageTimerTip.
  ///
  /// In en, this message translates to:
  /// **'Stage timer. Opens the Stage timer settings of “{name}”. Nothing changes until you save.'**
  String stageTimerTip(String name);

  /// No description provided for @removeTimerTip.
  ///
  /// In en, this message translates to:
  /// **'Remove timer. Removes the Stage timer from this segment. A timer that already runs does not change.'**
  String get removeTimerTip;

  /// No description provided for @saveTimerTip.
  ///
  /// In en, this message translates to:
  /// **'Save timer. Saves the Stage timer for this segment. A timer that already runs does not change.'**
  String get saveTimerTip;

  /// No description provided for @fixTitleTip.
  ///
  /// In en, this message translates to:
  /// **'Edit title. Moves the cursor to this title in the pasted list. Nothing is added.'**
  String get fixTitleTip;

  /// No description provided for @createSongFromTitleTip.
  ///
  /// In en, this message translates to:
  /// **'Create song. Opens a form for a new song with this title. When you save it, the song goes into the Library.'**
  String get createSongFromTitleTip;

  /// No description provided for @chooseVersionTip.
  ///
  /// In en, this message translates to:
  /// **'Choose a version. Shows the versions of this song in the Library. The version you select goes into the segment.'**
  String get chooseVersionTip;

  /// No description provided for @setlistAddTip.
  ///
  /// In en, this message translates to:
  /// **'Add {count, plural, =1{one song} other{{count} songs}} to {segment}. Adds the matched songs to the segment. Titles without a match stay in the list.'**
  String setlistAddTip(int count, String segment);

  /// No description provided for @addToSegmentWaitTip.
  ///
  /// In en, this message translates to:
  /// **'Add to {segment}. Adds the matched songs to the segment. It works when at least one song matches.'**
  String addToSegmentWaitTip(String segment);

  /// No description provided for @openInLiveTip.
  ///
  /// In en, this message translates to:
  /// **'Open in Live. Opens this rundown in Live. No slide is sent, so the screens do not change.'**
  String get openInLiveTip;

  /// No description provided for @keepRundownTip.
  ///
  /// In en, this message translates to:
  /// **'Keep rundown. Removes the request to delete it. The rundown stays as it is.'**
  String get keepRundownTip;

  /// No description provided for @deleteRundownTip.
  ///
  /// In en, this message translates to:
  /// **'Delete rundown. Deletes this rundown after you confirm. You cannot undo this.'**
  String get deleteRundownTip;

  /// No description provided for @segmentMediaTip.
  ///
  /// In en, this message translates to:
  /// **'Music, background & countdown. Opens the settings of “{name}”, with its logo and slide timing. Nothing changes until you save.'**
  String segmentMediaTip(String name);

  /// No description provided for @addToSegmentOpenTip.
  ///
  /// In en, this message translates to:
  /// **'Add to {segment}. Opens the Library for this segment. Nothing is added until you choose an item.'**
  String addToSegmentOpenTip(String segment);

  /// No description provided for @layoutBackTip.
  ///
  /// In en, this message translates to:
  /// **'{name}. Returns to the previous screen. Asks first if you have unsaved layout changes.'**
  String layoutBackTip(String name);

  /// No description provided for @undoDisplayTip.
  ///
  /// In en, this message translates to:
  /// **'Undo display change. Reverses your last change in this layout. Nothing is saved until you select Save to card.'**
  String get undoDisplayTip;

  /// No description provided for @layoutRedoTip.
  ///
  /// In en, this message translates to:
  /// **'Redo. Makes the change that you reversed again. Nothing is saved until you select Save to card.'**
  String get layoutRedoTip;

  /// No description provided for @layoutSaveTip.
  ///
  /// In en, this message translates to:
  /// **'Save to card. Saves this layout to this card only. A slide on air changes when you select it again.'**
  String get layoutSaveTip;

  /// No description provided for @layoutKeepTip.
  ///
  /// In en, this message translates to:
  /// **'Keep editing. Closes this question and returns to the layout editor. Nothing changes.'**
  String get layoutKeepTip;

  /// No description provided for @layoutDiscardTip.
  ///
  /// In en, this message translates to:
  /// **'Discard changes. Closes the layout editor without saving. Your layout changes are lost.'**
  String get layoutDiscardTip;

  /// No description provided for @audienceEditTip.
  ///
  /// In en, this message translates to:
  /// **'Audience. Switches this editor to the Audience layout. Your changes stay in the draft.'**
  String get audienceEditTip;

  /// No description provided for @stageEditTip.
  ///
  /// In en, this message translates to:
  /// **'Stage. Switches this editor to the Stage layout. Your changes stay in the draft.'**
  String get stageEditTip;

  /// No description provided for @applyLayoutTip.
  ///
  /// In en, this message translates to:
  /// **'Apply. Saves the layout to this card and closes the editor. A slide on air changes when you select it again.'**
  String get applyLayoutTip;

  /// No description provided for @addContentTip.
  ///
  /// In en, this message translates to:
  /// **'Add content. Opens the Library to choose what to add to this segment. Nothing is added until you choose.'**
  String get addContentTip;

  /// No description provided for @reloadPresetsTip.
  ///
  /// In en, this message translates to:
  /// **'Reload display presets. Loads the list of display presets from the booth again. Nothing changes.'**
  String get reloadPresetsTip;

  /// No description provided for @selectAllCardsTip.
  ///
  /// In en, this message translates to:
  /// **'Select all. Selects every card that you can change. Nothing changes until you choose an action.'**
  String get selectAllCardsTip;

  /// No description provided for @deselectAllCardsTip.
  ///
  /// In en, this message translates to:
  /// **'Deselect all. Clears the selection. The cards do not change.'**
  String get deselectAllCardsTip;

  /// No description provided for @copyLayoutTip.
  ///
  /// In en, this message translates to:
  /// **'Copy layout from {title}. Asks first, then replaces the layout of the other selected cards. Ctrl+Z restores the old layouts.'**
  String copyLayoutTip(String title);

  /// No description provided for @pickSongTip.
  ///
  /// In en, this message translates to:
  /// **'Select a song. Opens the song list for this placeholder card. The card does not change until you choose a song.'**
  String get pickSongTip;

  /// No description provided for @verseLayoutTip.
  ///
  /// In en, this message translates to:
  /// **'Verse layout. Opens the layout editor for this verse. Nothing changes until you save.'**
  String get verseLayoutTip;

  /// No description provided for @replaceFileTip.
  ///
  /// In en, this message translates to:
  /// **'Replace file. Opens the media Library. The file that you choose replaces the file of this card, and you cannot undo this.'**
  String get replaceFileTip;

  /// No description provided for @editLyricsTip.
  ///
  /// In en, this message translates to:
  /// **'Edit lyrics. Opens the lyrics of this song for editing. Changes to a live slide stay off the screens until you select Apply to Live.'**
  String get editLyricsTip;

  /// No description provided for @editLiturgyTip.
  ///
  /// In en, this message translates to:
  /// **'Edit liturgy. Opens this liturgy for editing. If it is on air, the screens update as you type.'**
  String get editLiturgyTip;

  /// No description provided for @editSlidesTip.
  ///
  /// In en, this message translates to:
  /// **'Edit slides. Opens the slides of this card for editing. If a slide is on air, the screens update as you type.'**
  String get editSlidesTip;

  /// No description provided for @chooseBackgroundTip.
  ///
  /// In en, this message translates to:
  /// **'Choose a background for this card. Opens the media Library to pick a background. The card changes only when you choose one.'**
  String get chooseBackgroundTip;

  /// No description provided for @restoreBackgroundTip.
  ///
  /// In en, this message translates to:
  /// **'Restore default background. Removes the background that you chose for this card. To use that background again, choose it.'**
  String get restoreBackgroundTip;

  /// No description provided for @editPowerPointTip.
  ///
  /// In en, this message translates to:
  /// **'Edit PowerPoint. Opens the slides of this file in the editor. Nothing changes until you save.'**
  String get editPowerPointTip;

  /// No description provided for @reviewFileTip.
  ///
  /// In en, this message translates to:
  /// **'Review file. Opens the slides of this file for review. Nothing changes until you save.'**
  String get reviewFileTip;

  /// No description provided for @prepareGraphicTip.
  ///
  /// In en, this message translates to:
  /// **'Prepare sermon point. Opens a draft graphic for this card. The screens do not change.'**
  String get prepareGraphicTip;

  /// No description provided for @editInTemplateTip.
  ///
  /// In en, this message translates to:
  /// **'Edit in template. Opens the template that this rundown came from. Nothing changes until you save.'**
  String get editInTemplateTip;

  /// No description provided for @openReferenceTip.
  ///
  /// In en, this message translates to:
  /// **'Open reference. Selects the card that this card refers to. Nothing changes.'**
  String get openReferenceTip;

  /// No description provided for @arrangeVideosTip.
  ///
  /// In en, this message translates to:
  /// **'Arrange slides & videos. Opens a panel to order the slides and videos of this deck. Each move is saved at once, and Undo reverses it.'**
  String get arrangeVideosTip;

  /// No description provided for @arrangeSlidesTip.
  ///
  /// In en, this message translates to:
  /// **'Arrange slides. Opens a panel to change the order of the slides. Each move is saved at once, and Undo reverses it.'**
  String get arrangeSlidesTip;

  /// No description provided for @createLiturgyTip.
  ///
  /// In en, this message translates to:
  /// **'Create liturgy. Opens a form for a new liturgy. Nothing is saved until you save it.'**
  String get createLiturgyTip;

  /// No description provided for @importDeckTip.
  ///
  /// In en, this message translates to:
  /// **'Import PDF or PowerPoint… Opens a file picker. The original file does not change.'**
  String get importDeckTip;

  /// No description provided for @pasteSongListTip.
  ///
  /// In en, this message translates to:
  /// **'Paste song list. Opens a pane to paste titles and match them to Library songs. Nothing is added until you add the songs.'**
  String get pasteSongListTip;

  /// No description provided for @driveDeckTip.
  ///
  /// In en, this message translates to:
  /// **'Import from Google Drive. Opens Google Drive to pick a presentation file. The original file does not change.'**
  String get driveDeckTip;

  /// No description provided for @imageSlidesTip.
  ///
  /// In en, this message translates to:
  /// **'Slides from images. Opens a panel to pick pictures and make a new presentation. Nothing is created until you confirm.'**
  String get imageSlidesTip;

  /// No description provided for @canvaImportTip.
  ///
  /// In en, this message translates to:
  /// **'Import from Canva. Opens Canva to pick a design to import as a presentation. Your Canva design does not change.'**
  String get canvaImportTip;

  /// No description provided for @canvaRunTip.
  ///
  /// In en, this message translates to:
  /// **'Canva. Opens the Canva import to show its progress or result. Nothing changes.'**
  String get canvaRunTip;

  /// No description provided for @laptopCardTip.
  ///
  /// In en, this message translates to:
  /// **'Speaker\'s laptop. Adds a card to this segment that shows the speaker\'s laptop screen. The screens do not change.'**
  String get laptopCardTip;

  /// No description provided for @uploadMediaCardTip.
  ///
  /// In en, this message translates to:
  /// **'Import file… Uploads a picture or video from this browser as a new Media card in this segment. The original stays on your computer.'**
  String get uploadMediaCardTip;

  /// No description provided for @uploadBackgroundTip.
  ///
  /// In en, this message translates to:
  /// **'Import background. Uploads a picture or video from this browser to the media library. No card changes.'**
  String get uploadBackgroundTip;

  /// No description provided for @importFileTip.
  ///
  /// In en, this message translates to:
  /// **'Import file… Opens a file picker and copies the files into the media library. The originals stay where they are.'**
  String get importFileTip;

  /// No description provided for @importBackgroundTip.
  ///
  /// In en, this message translates to:
  /// **'Import background. Opens a file picker and copies the files into the media library. The originals stay where they are.'**
  String get importBackgroundTip;

  /// No description provided for @canvaMediaTip.
  ///
  /// In en, this message translates to:
  /// **'Media from Canva. Opens Canva to pick pictures or videos. They are copied into the media library.'**
  String get canvaMediaTip;

  /// No description provided for @driveMediaTip.
  ///
  /// In en, this message translates to:
  /// **'Import from Google Drive. Opens Google Drive to pick pictures or videos. They are copied into the media library.'**
  String get driveMediaTip;

  /// No description provided for @tabAllTip.
  ///
  /// In en, this message translates to:
  /// **'All. Shows every kind of content in the list. Nothing changes.'**
  String get tabAllTip;

  /// No description provided for @tabSongsTip.
  ///
  /// In en, this message translates to:
  /// **'Songs. Shows only songs in the list. Nothing changes.'**
  String get tabSongsTip;

  /// No description provided for @tabLiturgyTip.
  ///
  /// In en, this message translates to:
  /// **'Liturgy. Shows only liturgies in the list. Nothing changes.'**
  String get tabLiturgyTip;

  /// No description provided for @tabScriptureTip.
  ///
  /// In en, this message translates to:
  /// **'Scripture. Shows only Bible readings in the list. Nothing changes.'**
  String get tabScriptureTip;

  /// No description provided for @tabTextTip.
  ///
  /// In en, this message translates to:
  /// **'Text. Shows only text cards in the list. Nothing changes.'**
  String get tabTextTip;

  /// No description provided for @tabPresentationsTip.
  ///
  /// In en, this message translates to:
  /// **'Presentations. Shows only presentations in the list. Nothing changes.'**
  String get tabPresentationsTip;

  /// No description provided for @tabMediaTip.
  ///
  /// In en, this message translates to:
  /// **'Images and videos. Shows only pictures and videos in the list. Nothing changes.'**
  String get tabMediaTip;

  /// No description provided for @tabBackgroundsTip.
  ///
  /// In en, this message translates to:
  /// **'Backgrounds. Shows only backgrounds: the built-in ones and your own files. The screens do not change.'**
  String get tabBackgroundsTip;

  /// No description provided for @tabPostersTip.
  ///
  /// In en, this message translates to:
  /// **'Posters & videos. Shows only posters and videos in the list. Nothing changes.'**
  String get tabPostersTip;

  /// No description provided for @addMediaTip.
  ///
  /// In en, this message translates to:
  /// **'Add media… Opens a file picker and copies the files into the media library. The originals stay where they are.'**
  String get addMediaTip;

  /// No description provided for @retryPreviewTip.
  ///
  /// In en, this message translates to:
  /// **'Retry preview. Tries to load the preview of this file again. The file does not change.'**
  String get retryPreviewTip;

  /// No description provided for @showMatchesTip.
  ///
  /// In en, this message translates to:
  /// **'Show matches. Shows the results from every collection. Nothing changes.'**
  String get showMatchesTip;

  /// No description provided for @showBackgroundsTip.
  ///
  /// In en, this message translates to:
  /// **'Backgrounds. Switches the list to backgrounds. Nothing changes.'**
  String get showBackgroundsTip;

  /// No description provided for @showPostersTip.
  ///
  /// In en, this message translates to:
  /// **'Posters & videos. Switches the list to posters and videos. Nothing changes.'**
  String get showPostersTip;

  /// No description provided for @reloadMediaTip.
  ///
  /// In en, this message translates to:
  /// **'Reload media library. Reads the list of pictures and videos again. Your files stay as they are.'**
  String get reloadMediaTip;

  /// No description provided for @loadingPreviewTip.
  ///
  /// In en, this message translates to:
  /// **'Loading preview… Gets the preview of this file. Nothing changes.'**
  String get loadingPreviewTip;

  /// No description provided for @saveCollectionTip.
  ///
  /// In en, this message translates to:
  /// **'Save collection. Puts this file in the collection that you named. The file itself does not change.'**
  String get saveCollectionTip;

  /// No description provided for @addSegmentTip.
  ///
  /// In en, this message translates to:
  /// **'Add segment. Opens a field for the name of a new segment. Nothing is added until you select Add.'**
  String get addSegmentTip;

  /// No description provided for @addSegmentNowTip.
  ///
  /// In en, this message translates to:
  /// **'Add. Adds a segment with this name at the end. Ctrl+Z removes it again.'**
  String get addSegmentNowTip;

  /// No description provided for @segmentMenuTip.
  ///
  /// In en, this message translates to:
  /// **'Actions for {name}. Opens a menu to change the name, music, background, Stage timer or position of this segment, or to remove it. Nothing changes until you choose an action.'**
  String segmentMenuTip(String name);

  /// No description provided for @emptySegmentTip.
  ///
  /// In en, this message translates to:
  /// **'Actions for {name}. Opens the menu for this empty segment. The screens do not change.'**
  String emptySegmentTip(String name);

  /// No description provided for @renameSegmentTip.
  ///
  /// In en, this message translates to:
  /// **'Rename. Lets you type a new name for this segment. Ctrl+Z restores the old name.'**
  String get renameSegmentTip;

  /// No description provided for @stageTimerMenuTip.
  ///
  /// In en, this message translates to:
  /// **'Set Stage timer. Opens the Stage timer settings of this segment. Nothing changes until you save.'**
  String get stageTimerMenuTip;

  /// No description provided for @segmentUpTip.
  ///
  /// In en, this message translates to:
  /// **'Move up. Moves this segment one place up in the rundown. Ctrl+Z moves it back.'**
  String get segmentUpTip;

  /// No description provided for @segmentDownTip.
  ///
  /// In en, this message translates to:
  /// **'Move down. Moves this segment one place down in the rundown. Ctrl+Z moves it back.'**
  String get segmentDownTip;

  /// No description provided for @clipMotionTip.
  ///
  /// In en, this message translates to:
  /// **'Play preview. Plays the clip here with no sound. The screens do not change.'**
  String get clipMotionTip;

  /// No description provided for @clipEnlargeTip.
  ///
  /// In en, this message translates to:
  /// **'Enlarge preview. Shows a bigger picture here. The screens do not change.'**
  String get clipEnlargeTip;

  /// No description provided for @deckBackListTip.
  ///
  /// In en, this message translates to:
  /// **'Back to presentations. Shows the list of presentations again. Nothing changes.'**
  String get deckBackListTip;

  /// No description provided for @deckViewerCloseTip.
  ///
  /// In en, this message translates to:
  /// **'Back to slides. Closes this view and returns to the slide list. The screens do not change.'**
  String get deckViewerCloseTip;

  /// No description provided for @deckEditTextTip.
  ///
  /// In en, this message translates to:
  /// **'Edit text. Shows the text of this box so you can correct it. Nothing changes until you type.'**
  String get deckEditTextTip;

  /// No description provided for @deckAddTextTip.
  ///
  /// In en, this message translates to:
  /// **'Text box. Adds a text box to this slide and saves it in the PPTX. Undo removes it.'**
  String get deckAddTextTip;

  /// No description provided for @deckAddRectTip.
  ///
  /// In en, this message translates to:
  /// **'Add rectangle. Adds a rectangle to this slide and saves it in the PPTX. Undo removes it.'**
  String get deckAddRectTip;

  /// No description provided for @deckRestoreObjectTip.
  ///
  /// In en, this message translates to:
  /// **'Restore position and size. Moves this object to its position and size in the file. Undo reverses this.'**
  String get deckRestoreObjectTip;

  /// No description provided for @previewRetryTip.
  ///
  /// In en, this message translates to:
  /// **'Retry preview. Loads the preview again. Nothing else changes.'**
  String get previewRetryTip;

  /// No description provided for @imageRowTip.
  ///
  /// In en, this message translates to:
  /// **'{name}. Selects or deselects this image. Images are added after you select Choose images.'**
  String imageRowTip(String name);

  /// No description provided for @imagePickTip.
  ///
  /// In en, this message translates to:
  /// **'Choose images. Adds the pictures you pick to this new presentation. Nothing is saved until you select Create presentation.'**
  String get imagePickTip;

  /// No description provided for @imageDriveTip.
  ///
  /// In en, this message translates to:
  /// **'Import from Google Drive. Adds a picture from Google Drive to this new presentation. Nothing is saved until you select Create presentation.'**
  String get imageDriveTip;

  /// No description provided for @slideEarlierNewTip.
  ///
  /// In en, this message translates to:
  /// **'Move up · {name}. Moves this slide one place up. Nothing is saved until you select Create presentation.'**
  String slideEarlierNewTip(String name);

  /// No description provided for @slideEarlierSavedTip.
  ///
  /// In en, this message translates to:
  /// **'Move up · {name}. Moves this slide one place up for all cards that use this presentation. Undo moves it back.'**
  String slideEarlierSavedTip(String name);

  /// No description provided for @slideLaterNewTip.
  ///
  /// In en, this message translates to:
  /// **'Move down · {name}. Moves this slide one place down. Nothing is saved until you select Create presentation.'**
  String slideLaterNewTip(String name);

  /// No description provided for @slideLaterSavedTip.
  ///
  /// In en, this message translates to:
  /// **'Move down · {name}. Moves this slide one place down for all cards that use this presentation. Undo moves it back.'**
  String slideLaterSavedTip(String name);

  /// No description provided for @imageRemoveTip.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}. Takes this picture out of the new presentation. The picture file is not deleted.'**
  String imageRemoveTip(String name);

  /// No description provided for @imageDeckCancelTip.
  ///
  /// In en, this message translates to:
  /// **'Cancel. Closes this window without creating the presentation. Nothing is saved.'**
  String get imageDeckCancelTip;

  /// No description provided for @imageDeckSaveTip.
  ///
  /// In en, this message translates to:
  /// **'Create presentation. Saves these images as a new presentation in the library. The screens do not change.'**
  String get imageDeckSaveTip;

  /// No description provided for @deckPageTip.
  ///
  /// In en, this message translates to:
  /// **'Page {n}. Shows page {n} of the file. The screens do not change.'**
  String deckPageTip(String n);

  /// No description provided for @deckRestoreParagraphTip.
  ///
  /// In en, this message translates to:
  /// **'Restore original paragraph. Restores the text from the PPTX file. Your correction for this paragraph is lost.'**
  String get deckRestoreParagraphTip;

  /// No description provided for @deckBackCurrentTip.
  ///
  /// In en, this message translates to:
  /// **'Back to current file. Leaves the comparison and shows the file that is on the card now. Nothing is replaced.'**
  String get deckBackCurrentTip;

  /// No description provided for @deckReplaceFileTip.
  ///
  /// In en, this message translates to:
  /// **'Replace file. Asks for a file, then this card uses it. The screens do not change.'**
  String get deckReplaceFileTip;

  /// No description provided for @deckReviewCloseTip.
  ///
  /// In en, this message translates to:
  /// **'Close. Closes this window after your edits are saved. Asks first if a save failed.'**
  String get deckReviewCloseTip;

  /// No description provided for @deckUploadTip.
  ///
  /// In en, this message translates to:
  /// **'Import presentation. Asks for a PDF or PPTX file and adds it to this segment. The screens do not change.'**
  String get deckUploadTip;

  /// No description provided for @deckPickAnotherTip.
  ///
  /// In en, this message translates to:
  /// **'Replace presentation file. Asks for another PDF or PPTX file for this card. The card keeps its position and title.'**
  String get deckPickAnotherTip;

  /// No description provided for @deckPickRetryTip.
  ///
  /// In en, this message translates to:
  /// **'Select presentation. Asks for a PDF or PPTX file for this card. The card keeps its position and title.'**
  String get deckPickRetryTip;

  /// No description provided for @deckVideoImportTip.
  ///
  /// In en, this message translates to:
  /// **'Import video… Copies a video from this computer into the media library. The card does not change until you place the video.'**
  String get deckVideoImportTip;

  /// No description provided for @deckVideoCanvaTip.
  ///
  /// In en, this message translates to:
  /// **'Import from Canva. Copies a video from Canva into the media library. The card does not change until you place the video.'**
  String get deckVideoCanvaTip;

  /// No description provided for @deckVideoCanvaMediaTip.
  ///
  /// In en, this message translates to:
  /// **'Media from Canva. Copies a video from Canva into the media library. The card does not change until you place the video.'**
  String get deckVideoCanvaMediaTip;

  /// No description provided for @deckVideoDriveTip.
  ///
  /// In en, this message translates to:
  /// **'Import from Google Drive. Copies a video from Google Drive into the media library. The card does not change until you place the video.'**
  String get deckVideoDriveTip;

  /// No description provided for @deckVideoReloadTip.
  ///
  /// In en, this message translates to:
  /// **'Retry preview. Loads the list of videos again. Nothing else changes.'**
  String get deckVideoReloadTip;

  /// No description provided for @deckVideoRemoveTip.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}. Takes this video out of the card. The file stays in the media library. Undo restores it.'**
  String deckVideoRemoveTip(String name);

  /// No description provided for @deckVideoEarlierTip.
  ///
  /// In en, this message translates to:
  /// **'Move earlier. Moves the selected slide or video one place earlier and saves at once. Undo moves it back.'**
  String get deckVideoEarlierTip;

  /// No description provided for @deckVideoLaterTip.
  ///
  /// In en, this message translates to:
  /// **'Move later. Moves the selected slide or video one place later and saves at once. Undo moves it back.'**
  String get deckVideoLaterTip;

  /// No description provided for @libraryUsesTip.
  ///
  /// In en, this message translates to:
  /// **'{label}. Opens a list of the cards that use this item. The screens do not change.'**
  String libraryUsesTip(String label);

  /// No description provided for @libraryOpenUseTip.
  ///
  /// In en, this message translates to:
  /// **'Open {name} in {segment}. Goes to this card in its rundown. The screens do not change.'**
  String libraryOpenUseTip(String name, String segment);

  /// No description provided for @libraryAddMenuTip.
  ///
  /// In en, this message translates to:
  /// **'{label}. Opens a list of rundowns and segments. Nothing is added until you choose one.'**
  String libraryAddMenuTip(String label);

  /// No description provided for @libraryAddToTip.
  ///
  /// In en, this message translates to:
  /// **'Add to {segment}. Adds it as a card in this segment. The screens do not change.'**
  String libraryAddToTip(String segment);

  /// No description provided for @readingGoTextTip.
  ///
  /// In en, this message translates to:
  /// **'Go to text. Moves to this part in the text box so you can edit it. Nothing changes until you type.'**
  String get readingGoTextTip;

  /// No description provided for @readingBothScreensTip.
  ///
  /// In en, this message translates to:
  /// **'Show both screens. Returns to the preview of both screens. The screens do not change.'**
  String get readingBothScreensTip;

  /// No description provided for @readingBackSlidesTip.
  ///
  /// In en, this message translates to:
  /// **'Back to slides. Returns to the list of slides. The screens do not change.'**
  String get readingBackSlidesTip;

  /// No description provided for @lyricEnlargeTip.
  ///
  /// In en, this message translates to:
  /// **'Enlarge one screen. Shows the preview of one screen in a larger size here. The screens do not change.'**
  String get lyricEnlargeTip;

  /// No description provided for @readingSaveCardTip.
  ///
  /// In en, this message translates to:
  /// **'Save to card. Saves the reading in the library and uses it on this card. The screens do not change.'**
  String get readingSaveCardTip;

  /// No description provided for @readingSaveChangesTip.
  ///
  /// In en, this message translates to:
  /// **'Save changes. Saves the reading in the library. Cards that use it get the new text. It cannot save while the reading is on the screens.'**
  String get readingSaveChangesTip;

  /// No description provided for @readingSaveLibraryTip.
  ///
  /// In en, this message translates to:
  /// **'Save to library. Saves this reading in the library. The screens do not change.'**
  String get readingSaveLibraryTip;

  /// No description provided for @readingAddTip.
  ///
  /// In en, this message translates to:
  /// **'Add to {segment}. Saves this reading in the library and adds it as a card in {segment}. The screens do not change.'**
  String readingAddTip(String segment);

  /// No description provided for @lyricPasteCancelTip.
  ///
  /// In en, this message translates to:
  /// **'Cancel. Closes the paste box without using the text. Nothing is saved.'**
  String get lyricPasteCancelTip;

  /// No description provided for @lyricPasteApplyTip.
  ///
  /// In en, this message translates to:
  /// **'Apply. Puts the pasted lines into this language. Nothing is saved until you select Save changes.'**
  String get lyricPasteApplyTip;

  /// No description provided for @lyricPasteTip.
  ///
  /// In en, this message translates to:
  /// **'Paste lyrics · {label}. Opens a box to paste the lines for this language. Nothing changes until you select Apply.'**
  String lyricPasteTip(String label);

  /// No description provided for @lyricAddLanguageTip.
  ///
  /// In en, this message translates to:
  /// **'Add language. Adds a column for another language and opens the paste box. Nothing is saved until you select Save changes.'**
  String get lyricAddLanguageTip;

  /// No description provided for @lyricFindGapTip.
  ///
  /// In en, this message translates to:
  /// **'Find empty line. Moves to the next empty line in the lyrics. Nothing changes.'**
  String get lyricFindGapTip;

  /// No description provided for @lyricSaveTip.
  ///
  /// In en, this message translates to:
  /// **'Save changes. Saves the lyrics of all languages in the song library. It cannot save while the song is on the screens.'**
  String get lyricSaveTip;

  /// No description provided for @refineTip.
  ///
  /// In en, this message translates to:
  /// **'Refine lyrics. Checks spelling, the chorus and slide breaks. The lyrics change only if you accept a suggestion.'**
  String get refineTip;

  /// No description provided for @lyricOptionsTip.
  ///
  /// In en, this message translates to:
  /// **'Review options. Check words and spelling or fit lyrics to slides. The lyrics change only if you accept a suggestion.'**
  String get lyricOptionsTip;

  /// No description provided for @lyricReviewCancelTip.
  ///
  /// In en, this message translates to:
  /// **'Cancel review. Stops the check that is running. The lyrics stay as they are.'**
  String get lyricReviewCancelTip;

  /// No description provided for @lyricReviewPrevTip.
  ///
  /// In en, this message translates to:
  /// **'Previous suggestion. Shows the previous suggestion. The lyrics do not change.'**
  String get lyricReviewPrevTip;

  /// No description provided for @lyricReviewNextTip.
  ///
  /// In en, this message translates to:
  /// **'Next suggestion. Shows the next suggestion. The lyrics do not change.'**
  String get lyricReviewNextTip;

  /// No description provided for @lyricSuggestionsCloseTip.
  ///
  /// In en, this message translates to:
  /// **'Close review. Closes the suggestions. Suggestions you did not accept are not used.'**
  String get lyricSuggestionsCloseTip;

  /// No description provided for @clipReplaceTip.
  ///
  /// In en, this message translates to:
  /// **'Replace file. Opens the media list to choose another file for this card. The screens do not change.'**
  String get clipReplaceTip;

  /// No description provided for @clipAudioTip.
  ///
  /// In en, this message translates to:
  /// **'Audio. Shows or hides the volume and fade settings. Nothing changes until you select Apply to card.'**
  String get clipAudioTip;

  /// No description provided for @clipGoStartTip.
  ///
  /// In en, this message translates to:
  /// **'Go to clip start. Moves the preview to the start point you set. The clip does not change.'**
  String get clipGoStartTip;

  /// No description provided for @clipGoEndTip.
  ///
  /// In en, this message translates to:
  /// **'Go to clip end. Moves the preview to the end point you set. The clip does not change.'**
  String get clipGoEndTip;

  /// No description provided for @clipPlayTip.
  ///
  /// In en, this message translates to:
  /// **'{name}. Plays the selected part here with no sound. The screens do not change.'**
  String clipPlayTip(String name);

  /// No description provided for @clipPauseTip.
  ///
  /// In en, this message translates to:
  /// **'Pause. Stops the silent preview here. The screens do not change.'**
  String get clipPauseTip;

  /// No description provided for @clipCancelTip.
  ///
  /// In en, this message translates to:
  /// **'Cancel. Closes this window. Asks first if you changed the playback.'**
  String get clipCancelTip;

  /// No description provided for @clipApplyTip.
  ///
  /// In en, this message translates to:
  /// **'Apply to card. Saves these playback settings on this card and closes the window. You can change them again at any time.'**
  String get clipApplyTip;

  /// No description provided for @clipTimingCancelTip.
  ///
  /// In en, this message translates to:
  /// **'Cancel. Closes the timing settings without saving. The card does not change.'**
  String get clipTimingCancelTip;

  /// No description provided for @clipTimingApplyTip.
  ///
  /// In en, this message translates to:
  /// **'Apply to card. Saves this timing on the card. You can change it again at any time.'**
  String get clipTimingApplyTip;

  /// No description provided for @pasteCancelTip.
  ///
  /// In en, this message translates to:
  /// **'Cancel. Closes this window without saving. Asks first if you typed something.'**
  String get pasteCancelTip;

  /// No description provided for @pasteAddTip.
  ///
  /// In en, this message translates to:
  /// **'Add to {segment}. Adds your text as a card in {segment}. The screens do not change.'**
  String pasteAddTip(String segment);

  /// No description provided for @pastePagesTip.
  ///
  /// In en, this message translates to:
  /// **'Slide previews. Shows how the song splits into slides. The screens do not change.'**
  String get pastePagesTip;

  /// No description provided for @pasteSettingsTip.
  ///
  /// In en, this message translates to:
  /// **'Lyric settings. Shows or hides the settings for splitting lyrics into slides. The screens do not change.'**
  String get pasteSettingsTip;

  /// No description provided for @pasteLinesTip.
  ///
  /// In en, this message translates to:
  /// **'{name}. Sets how many lines go on each slide. The preview changes and nothing is saved yet.'**
  String pasteLinesTip(String name);

  /// No description provided for @pasteRestoreTip.
  ///
  /// In en, this message translates to:
  /// **'Restore original lyrics. Restores the lyrics as you first pasted them. Your edits in this window are lost.'**
  String get pasteRestoreTip;

  /// No description provided for @pasteGoLineTip.
  ///
  /// In en, this message translates to:
  /// **'Go to line {line}. Selects that line in the lyrics. Nothing changes.'**
  String pasteGoLineTip(int line);

  /// No description provided for @pasteAddSongTip.
  ///
  /// In en, this message translates to:
  /// **'Add to {segment}. Saves the song in the library and adds it as a card in {segment}. The screens do not change.'**
  String pasteAddSongTip(String segment);

  /// No description provided for @pasteOpenSongTip.
  ///
  /// In en, this message translates to:
  /// **'Edit lyrics. Continues with the song that is already saved in the library. The screens do not change.'**
  String get pasteOpenSongTip;

  /// No description provided for @pasteSaveSongTip.
  ///
  /// In en, this message translates to:
  /// **'Save in {library}. Saves the new song in that library and closes this window. The screens do not change.'**
  String pasteSaveSongTip(String library);

  /// No description provided for @pasteLyricsTip.
  ///
  /// In en, this message translates to:
  /// **'Lyrics. Returns to the lyrics text. Nothing changes.'**
  String get pasteLyricsTip;

  /// No description provided for @segSafeTip.
  ///
  /// In en, this message translates to:
  /// **'Safe area. Shows or hides the safe area frame on the preview. The screens do not change.'**
  String get segSafeTip;

  /// No description provided for @segSamplePrevTip.
  ///
  /// In en, this message translates to:
  /// **'Previous sample. Shows the previous sample card in the preview. The screens do not change.'**
  String get segSamplePrevTip;

  /// No description provided for @segSampleNextTip.
  ///
  /// In en, this message translates to:
  /// **'Next sample. Shows the next sample card in the preview. The screens do not change.'**
  String get segSampleNextTip;

  /// No description provided for @segPositionResetTip.
  ///
  /// In en, this message translates to:
  /// **'Reset position and size. Moves this box to its default place and size. Nothing is saved until you save the segment.'**
  String get segPositionResetTip;

  /// No description provided for @segReloadTip.
  ///
  /// In en, this message translates to:
  /// **'Reload media library. Loads the list of files again. Nothing is deleted.'**
  String get segReloadTip;

  /// No description provided for @segImportMusicTip.
  ///
  /// In en, this message translates to:
  /// **'Add audio. Copies an audio file you choose into the media library and adds it to this segment. Nothing is saved until you save the segment.'**
  String get segImportMusicTip;

  /// No description provided for @segFollowTip.
  ///
  /// In en, this message translates to:
  /// **'Use segment timing. Makes {name} follow the timing of the segment. Nothing is saved until you save the segment.'**
  String segFollowTip(String name);

  /// No description provided for @segFollowUndoTip.
  ///
  /// In en, this message translates to:
  /// **'Undo. Takes back the choice to use segment timing for {name}. Nothing is saved yet.'**
  String segFollowUndoTip(String name);

  /// No description provided for @segTrackUpTip.
  ///
  /// In en, this message translates to:
  /// **'Move {name} up. Moves it one place up in the music list. Nothing is saved until you save the segment.'**
  String segTrackUpTip(String name);

  /// No description provided for @segTrackDownTip.
  ///
  /// In en, this message translates to:
  /// **'Move {name} down. Moves it one place down in the music list. Nothing is saved until you save the segment.'**
  String segTrackDownTip(String name);

  /// No description provided for @removeTrackTip.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}. Takes this track out of the music list. The file stays in the media library. Nothing is saved until you save the segment.'**
  String removeTrackTip(String name);

  /// No description provided for @segReviewTimeTip.
  ///
  /// In en, this message translates to:
  /// **'Preview countdown. Shows the countdown in the preview. The screens do not change.'**
  String get segReviewTimeTip;

  /// No description provided for @segReviewEndTip.
  ///
  /// In en, this message translates to:
  /// **'Preview end message. Shows the end message in the preview. The screens do not change.'**
  String get segReviewEndTip;

  /// No description provided for @segDiscardTip.
  ///
  /// In en, this message translates to:
  /// **'Discard changes. Closes the editor and drops your edits. You cannot undo this.'**
  String get segDiscardTip;

  /// No description provided for @segKeepTip.
  ///
  /// In en, this message translates to:
  /// **'Keep editing. Returns to the editor. Your edits stay.'**
  String get segKeepTip;

  /// No description provided for @segRestoreTip.
  ///
  /// In en, this message translates to:
  /// **'Restore saved segment settings. Restores the saved settings in this editor. Asks first if you changed something.'**
  String get segRestoreTip;

  /// No description provided for @segCancelTip.
  ///
  /// In en, this message translates to:
  /// **'Cancel. Closes the editor. Asks first if you changed something.'**
  String get segCancelTip;

  /// No description provided for @segSaveTip.
  ///
  /// In en, this message translates to:
  /// **'Save segment. Saves these settings for all cards in this segment. The screens do not change now.'**
  String get segSaveTip;

  /// No description provided for @segSaveStartTip.
  ///
  /// In en, this message translates to:
  /// **'Save & start countdown. Saves the segment and starts the countdown on the screens now.'**
  String get segSaveStartTip;

  /// No description provided for @segSaveStopTip.
  ///
  /// In en, this message translates to:
  /// **'Save & stop countdown. Saves the segment and stops the countdown on the screens now.'**
  String get segSaveStopTip;

  /// No description provided for @segSaveUpdateTip.
  ///
  /// In en, this message translates to:
  /// **'Save & update countdown. Saves the segment and changes the running countdown on the screens now.'**
  String get segSaveUpdateTip;

  /// No description provided for @orderOpenTip.
  ///
  /// In en, this message translates to:
  /// **'Song order. Shows the verses, choruses and repeats. The screens do not change.'**
  String get orderOpenTip;

  /// No description provided for @orderOnceTip.
  ///
  /// In en, this message translates to:
  /// **'Lyric order without repeats. Uses the order of the lyrics without repeats. Undo order change restores the previous order.'**
  String get orderOnceTip;

  /// No description provided for @orderUseLibraryTip.
  ///
  /// In en, this message translates to:
  /// **'Use library order. This card follows the song order in the library. Undo order change restores the previous order.'**
  String get orderUseLibraryTip;

  /// No description provided for @orderPickTip.
  ///
  /// In en, this message translates to:
  /// **'{order}. Shows the available song orders. Press Esc to close the list without a change.'**
  String orderPickTip(String order);

  /// No description provided for @orderUndoTip.
  ///
  /// In en, this message translates to:
  /// **'Undo order change. Restores the song order from before your last change. It saves at once.'**
  String get orderUndoTip;

  /// No description provided for @orderAddMenuTip.
  ///
  /// In en, this message translates to:
  /// **'Add section. Opens a list of sections to add to the order. Nothing is added until you choose one.'**
  String get orderAddMenuTip;

  /// No description provided for @orderRepeatTip.
  ///
  /// In en, this message translates to:
  /// **'Repeat. Puts another copy of this section right after it. Undo order change removes the copy.'**
  String get orderRepeatTip;

  /// No description provided for @orderInsertNextTip.
  ///
  /// In en, this message translates to:
  /// **'Add after the live section. Puts another copy of this section right after the live one. Undo order change removes the copy.'**
  String get orderInsertNextTip;

  /// No description provided for @orderAddTwoTip.
  ///
  /// In en, this message translates to:
  /// **'Repeat twice more. Puts two more copies of this section right after it. Undo order change removes the copies.'**
  String get orderAddTwoTip;

  /// No description provided for @orderEarlierTip.
  ///
  /// In en, this message translates to:
  /// **'Move up. Moves this section one place up in the song order. Undo order change moves it back.'**
  String get orderEarlierTip;

  /// No description provided for @orderLaterTip.
  ///
  /// In en, this message translates to:
  /// **'Move down. Moves this section one place down in the song order. Undo order change moves it back.'**
  String get orderLaterTip;

  /// No description provided for @orderTakeOutTip.
  ///
  /// In en, this message translates to:
  /// **'Remove from order. Takes this section out of the order, not out of the song. Undo order change restores it.'**
  String get orderTakeOutTip;

  /// No description provided for @entranceResetTip.
  ///
  /// In en, this message translates to:
  /// **'Reset duration and motion. Sets the duration and motion back to the defaults. Ctrl+Z restores your values.'**
  String get entranceResetTip;

  /// No description provided for @entrancePreviewTip.
  ///
  /// In en, this message translates to:
  /// **'Preview animation. Plays the animation in the small preview. The screens do not change.'**
  String get entrancePreviewTip;

  /// No description provided for @overlayToggleTip.
  ///
  /// In en, this message translates to:
  /// **'{name}. Shows or hides it in the preview only. The screens do not change.'**
  String overlayToggleTip(String name);

  /// No description provided for @sampleBackTip.
  ///
  /// In en, this message translates to:
  /// **'Previous sample. Shows the previous sample slide in the preview. The screens do not change.'**
  String get sampleBackTip;

  /// No description provided for @sampleNextTip.
  ///
  /// In en, this message translates to:
  /// **'Next sample. Shows the next sample slide in the preview. The screens do not change.'**
  String get sampleNextTip;

  /// No description provided for @editStageTip.
  ///
  /// In en, this message translates to:
  /// **'Edit Stage layout. Opens the Stage layout of this preset in the editor. Your unsaved changes stay.'**
  String get editStageTip;

  /// No description provided for @lyricPositionTip.
  ///
  /// In en, this message translates to:
  /// **'{name}. Moves the text to this position on the slide. Ctrl+Z moves it back.'**
  String lyricPositionTip(String name);

  /// No description provided for @replaceTip.
  ///
  /// In en, this message translates to:
  /// **'Replace. Replaces this picture with a file that you choose. Ctrl+Z restores the old picture.'**
  String get replaceTip;

  /// No description provided for @removePictureTip.
  ///
  /// In en, this message translates to:
  /// **'Remove. Takes the picture off this element. Ctrl+Z restores it.'**
  String get removePictureTip;

  /// No description provided for @layerBackTip.
  ///
  /// In en, this message translates to:
  /// **'Move layer back. Puts the selected layer one step behind. Ctrl+Z moves it forward again.'**
  String get layerBackTip;

  /// No description provided for @layerForwardTip.
  ///
  /// In en, this message translates to:
  /// **'Move layer forward. Puts the selected layer one step in front. Ctrl+Z moves it back again.'**
  String get layerForwardTip;

  /// No description provided for @removeLayerTip.
  ///
  /// In en, this message translates to:
  /// **'Remove. Takes the selected layer out of this style. Ctrl+Z restores it.'**
  String get removeLayerTip;

  /// No description provided for @browseFileTip.
  ///
  /// In en, this message translates to:
  /// **'Select local file. Adds the file that you choose to the media library and uses it. The original file does not change.'**
  String get browseFileTip;

  /// No description provided for @openInEditorTip.
  ///
  /// In en, this message translates to:
  /// **'Open in editor. Loads this saved version into the editor as a draft. Nothing is saved until you select Save preset.'**
  String get openInEditorTip;

  /// No description provided for @closeCompareTip.
  ///
  /// In en, this message translates to:
  /// **'Close comparison. Returns to the editor. Nothing changes.'**
  String get closeCompareTip;

  /// No description provided for @layoutRefreshTip.
  ///
  /// In en, this message translates to:
  /// **'Retry preview. Loads the preview again. The screens do not change.'**
  String get layoutRefreshTip;

  /// No description provided for @backToEditorTip.
  ///
  /// In en, this message translates to:
  /// **'Back to editor. Closes the large preview. Nothing changes.'**
  String get backToEditorTip;

  /// No description provided for @prevSlideTip.
  ///
  /// In en, this message translates to:
  /// **'Previous slide. Shows the previous slide in the preview. The screens do not change.'**
  String get prevSlideTip;

  /// No description provided for @nextSlideTip.
  ///
  /// In en, this message translates to:
  /// **'Next slide. Shows the next slide in the preview. The screens do not change.'**
  String get nextSlideTip;

  /// No description provided for @showElementTip.
  ///
  /// In en, this message translates to:
  /// **'Show {name}. Makes this element visible on this screen again. Ctrl+Z hides it again.'**
  String showElementTip(String name);

  /// No description provided for @hideElementTip.
  ///
  /// In en, this message translates to:
  /// **'Hide {name}. Takes this element off this screen. Ctrl+Z shows it again.'**
  String hideElementTip(String name);

  /// No description provided for @unlockTip.
  ///
  /// In en, this message translates to:
  /// **'Unlock position and size. Lets you move and resize this element again. Ctrl+Z locks it again.'**
  String get unlockTip;

  /// No description provided for @lockTip.
  ///
  /// In en, this message translates to:
  /// **'Lock position and size. Stops this element from being moved or resized. Ctrl+Z unlocks it.'**
  String get lockTip;

  /// No description provided for @outputBackToTip.
  ///
  /// In en, this message translates to:
  /// **'Back to {screen}. Closes the overview of all screens. Nothing changes.'**
  String outputBackToTip(String screen);

  /// No description provided for @overviewTip.
  ///
  /// In en, this message translates to:
  /// **'All screens. Shows the screens together so you can compare them. Nothing changes on the screens.'**
  String get overviewTip;

  /// No description provided for @compareScreensTip.
  ///
  /// In en, this message translates to:
  /// **'Compare screens. Shows the screens together so you can compare them. Nothing changes on the screens.'**
  String get compareScreensTip;

  /// No description provided for @oneScreenTip.
  ///
  /// In en, this message translates to:
  /// **'Show one screen. Returns to one screen at a time. Nothing changes on the screens.'**
  String get oneScreenTip;

  /// No description provided for @enlargeTip.
  ///
  /// In en, this message translates to:
  /// **'Enlarge preview. Opens the preview in a large view. Nothing changes.'**
  String get enlargeTip;

  /// No description provided for @slideBreaksTip.
  ///
  /// In en, this message translates to:
  /// **'Slide breaks. Shows or hides the controls for where the verse splits into slides. Nothing changes until you save.'**
  String get slideBreaksTip;

  /// No description provided for @addElementTip.
  ///
  /// In en, this message translates to:
  /// **'Add element. Opens a list of elements to add. Nothing is added until you pick one.'**
  String get addElementTip;

  /// No description provided for @addItemTip.
  ///
  /// In en, this message translates to:
  /// **'{name}. Adds this element to the layout. Ctrl+Z removes it.'**
  String addItemTip(String name);

  /// No description provided for @elementDetailsTip.
  ///
  /// In en, this message translates to:
  /// **'View details. Opens the settings of this element. Nothing changes.'**
  String get elementDetailsTip;

  /// No description provided for @copyTextStyleTip.
  ///
  /// In en, this message translates to:
  /// **'Copy text style. Remembers the font and style of this text. Nothing changes on the screens.'**
  String get copyTextStyleTip;

  /// No description provided for @pasteTextStyleTip.
  ///
  /// In en, this message translates to:
  /// **'Paste text style. Gives this text the copied font and style. Ctrl+Z restores the old style.'**
  String get pasteTextStyleTip;

  /// No description provided for @duplicateElementTip.
  ///
  /// In en, this message translates to:
  /// **'Duplicate element. Adds a copy of this element next to it. Ctrl+Z removes the copy.'**
  String get duplicateElementTip;

  /// No description provided for @deleteElementTip.
  ///
  /// In en, this message translates to:
  /// **'Delete element. Removes this element from the layout. Ctrl+Z restores it.'**
  String get deleteElementTip;

  /// No description provided for @designsTitle.
  ///
  /// In en, this message translates to:
  /// **'Ready-made elements'**
  String get designsTitle;

  /// No description provided for @designsOpenTip.
  ///
  /// In en, this message translates to:
  /// **'Ready-made elements. Opens a gallery of designs for names, titles, Bible verses, announcements and countdowns. Nothing is added until you select one.'**
  String get designsOpenTip;

  /// No description provided for @designsHint.
  ///
  /// In en, this message translates to:
  /// **'Select one to add it. Names and titles come from the rundown on air, and the verse comes from the Bible slide. You can change the colour, size and font of each part.'**
  String get designsHint;

  /// No description provided for @designsSpeaker.
  ///
  /// In en, this message translates to:
  /// **'Speaker name'**
  String get designsSpeaker;

  /// No description provided for @designsSermon.
  ///
  /// In en, this message translates to:
  /// **'Sermon title'**
  String get designsSermon;

  /// No description provided for @designsVerse.
  ///
  /// In en, this message translates to:
  /// **'Bible verse'**
  String get designsVerse;

  /// No description provided for @designsSong.
  ///
  /// In en, this message translates to:
  /// **'Songs'**
  String get designsSong;

  /// No description provided for @designsBroadcast.
  ///
  /// In en, this message translates to:
  /// **'Livestream'**
  String get designsBroadcast;

  /// No description provided for @designsNotice.
  ///
  /// In en, this message translates to:
  /// **'Announcements and offering'**
  String get designsNotice;

  /// No description provided for @designsBefore.
  ///
  /// In en, this message translates to:
  /// **'Before the service'**
  String get designsBefore;

  /// No description provided for @designGlass.
  ///
  /// In en, this message translates to:
  /// **'Glass'**
  String get designGlass;

  /// No description provided for @designPorcelain.
  ///
  /// In en, this message translates to:
  /// **'Porcelain'**
  String get designPorcelain;

  /// No description provided for @designElegant.
  ///
  /// In en, this message translates to:
  /// **'Elegant'**
  String get designElegant;

  /// No description provided for @designUnderline.
  ///
  /// In en, this message translates to:
  /// **'Underline'**
  String get designUnderline;

  /// No description provided for @designFrame.
  ///
  /// In en, this message translates to:
  /// **'Frame'**
  String get designFrame;

  /// No description provided for @designEditorial.
  ///
  /// In en, this message translates to:
  /// **'Editorial'**
  String get designEditorial;

  /// No description provided for @designCinema.
  ///
  /// In en, this message translates to:
  /// **'Cinema'**
  String get designCinema;

  /// No description provided for @designTitleLower.
  ///
  /// In en, this message translates to:
  /// **'Title at the bottom'**
  String get designTitleLower;

  /// No description provided for @designVerseLabel.
  ///
  /// In en, this message translates to:
  /// **'Verse label'**
  String get designVerseLabel;

  /// No description provided for @designVerseCenter.
  ///
  /// In en, this message translates to:
  /// **'Centred verse'**
  String get designVerseCenter;

  /// No description provided for @designVerseCard.
  ///
  /// In en, this message translates to:
  /// **'Reading card'**
  String get designVerseCard;

  /// No description provided for @designQuote.
  ///
  /// In en, this message translates to:
  /// **'Quote'**
  String get designQuote;

  /// No description provided for @designSongTag.
  ///
  /// In en, this message translates to:
  /// **'Song title'**
  String get designSongTag;

  /// No description provided for @designSegmentTag.
  ///
  /// In en, this message translates to:
  /// **'Segment tag'**
  String get designSegmentTag;

  /// No description provided for @designLiveBadge.
  ///
  /// In en, this message translates to:
  /// **'LIVE badge'**
  String get designLiveBadge;

  /// No description provided for @designTicker.
  ///
  /// In en, this message translates to:
  /// **'News ticker'**
  String get designTicker;

  /// No description provided for @designAnnouncement.
  ///
  /// In en, this message translates to:
  /// **'Announcement card'**
  String get designAnnouncement;

  /// No description provided for @designQris.
  ///
  /// In en, this message translates to:
  /// **'Offering QR code'**
  String get designQris;

  /// No description provided for @designCountdown.
  ///
  /// In en, this message translates to:
  /// **'Countdown'**
  String get designCountdown;

  /// No description provided for @designWelcome.
  ///
  /// In en, this message translates to:
  /// **'Welcome'**
  String get designWelcome;

  /// No description provided for @designParts.
  ///
  /// In en, this message translates to:
  /// **'Parts'**
  String get designParts;

  /// No description provided for @designPartTip.
  ///
  /// In en, this message translates to:
  /// **'{name}. Selects this part so that you can change it. Nothing changes on the screens.'**
  String designPartTip(String name);

  /// No description provided for @designDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete the full element'**
  String get designDelete;

  /// No description provided for @designDeleteTip.
  ///
  /// In en, this message translates to:
  /// **'Delete the full element. Removes all parts of this ready-made element from the layout. Ctrl+Z restores them.'**
  String get designDeleteTip;

  /// No description provided for @designFill.
  ///
  /// In en, this message translates to:
  /// **'Fill from the rundown'**
  String get designFill;

  /// No description provided for @designFillHint.
  ///
  /// In en, this message translates to:
  /// **'On the screens, the card on air gives this text. The text below is only an example for the editor. If the card has no value, this text does not show.'**
  String get designFillHint;

  /// No description provided for @designFieldTyped.
  ///
  /// In en, this message translates to:
  /// **'Typed text'**
  String get designFieldTyped;

  /// No description provided for @designFieldSpeaker.
  ///
  /// In en, this message translates to:
  /// **'Speaker'**
  String get designFieldSpeaker;

  /// No description provided for @designFieldTopic.
  ///
  /// In en, this message translates to:
  /// **'Title or topic'**
  String get designFieldTopic;

  /// No description provided for @designFieldSegment.
  ///
  /// In en, this message translates to:
  /// **'Segment name'**
  String get designFieldSegment;

  /// No description provided for @designFieldInitials.
  ///
  /// In en, this message translates to:
  /// **'Speaker initials'**
  String get designFieldInitials;

  /// No description provided for @designFieldTitle.
  ///
  /// In en, this message translates to:
  /// **'Card name'**
  String get designFieldTitle;

  /// No description provided for @designFieldService.
  ///
  /// In en, this message translates to:
  /// **'Service name'**
  String get designFieldService;

  /// No description provided for @designFieldClock.
  ///
  /// In en, this message translates to:
  /// **'Current time'**
  String get designFieldClock;

  /// No description provided for @designFieldCountdown.
  ///
  /// In en, this message translates to:
  /// **'Segment countdown'**
  String get designFieldCountdown;

  /// No description provided for @designFieldLines.
  ///
  /// In en, this message translates to:
  /// **'Typed lines, one at a time'**
  String get designFieldLines;

  /// No description provided for @designFillServiceHint.
  ///
  /// In en, this message translates to:
  /// **'On the screens, the name of the service on air gives this text. The text below is only an example for the editor.'**
  String get designFillServiceHint;

  /// No description provided for @designFillClockHint.
  ///
  /// In en, this message translates to:
  /// **'On the screens, this text shows the time of the booth computer. The text below is only an example for the editor.'**
  String get designFillClockHint;

  /// No description provided for @designFillCountdownHint.
  ///
  /// In en, this message translates to:
  /// **'On the screens, this text shows the time left on the countdown of the segment on air. Set the countdown in the segment. Without a countdown, this text does not show.'**
  String get designFillCountdownHint;

  /// No description provided for @designFillLinesHint.
  ///
  /// In en, this message translates to:
  /// **'Type one line for each announcement. On the screens, the lines show one at a time, each for 8 seconds.'**
  String get designFillLinesHint;

  /// No description provided for @hugFollow.
  ///
  /// In en, this message translates to:
  /// **'Follow the text'**
  String get hugFollow;

  /// No description provided for @hugTarget.
  ///
  /// In en, this message translates to:
  /// **'Text to follow'**
  String get hugTarget;

  /// No description provided for @hugAllText.
  ///
  /// In en, this message translates to:
  /// **'All text of this element'**
  String get hugAllText;

  /// No description provided for @hugSide.
  ///
  /// In en, this message translates to:
  /// **'Position to the text'**
  String get hugSide;

  /// No description provided for @hugFill.
  ///
  /// In en, this message translates to:
  /// **'Behind the text'**
  String get hugFill;

  /// No description provided for @hugLeft.
  ///
  /// In en, this message translates to:
  /// **'Left of the text'**
  String get hugLeft;

  /// No description provided for @hugRight.
  ///
  /// In en, this message translates to:
  /// **'Right of the text'**
  String get hugRight;

  /// No description provided for @hugTop.
  ///
  /// In en, this message translates to:
  /// **'Above the text'**
  String get hugTop;

  /// No description provided for @hugBottom.
  ///
  /// In en, this message translates to:
  /// **'Below the text'**
  String get hugBottom;

  /// No description provided for @hugTopLeft.
  ///
  /// In en, this message translates to:
  /// **'Top-left corner'**
  String get hugTopLeft;

  /// No description provided for @hugTopRight.
  ///
  /// In en, this message translates to:
  /// **'Top-right corner'**
  String get hugTopRight;

  /// No description provided for @hugHeight.
  ///
  /// In en, this message translates to:
  /// **'Same height as the text'**
  String get hugHeight;

  /// No description provided for @hugSpace.
  ///
  /// In en, this message translates to:
  /// **'Space from the text'**
  String get hugSpace;

  /// No description provided for @copyStageToTip.
  ///
  /// In en, this message translates to:
  /// **'Copy to {screen}. Replaces the Stage layout of {screen} with this one. Ctrl+Z restores the old layout.'**
  String copyStageToTip(String screen);

  /// No description provided for @copyStyleToTip.
  ///
  /// In en, this message translates to:
  /// **'Copy to {screen}. Replaces the layout and background of {screen} with this one. Ctrl+Z restores the old ones.'**
  String copyStyleToTip(String screen);

  /// No description provided for @restoreSavedTip.
  ///
  /// In en, this message translates to:
  /// **'Restore saved layout. Restores the layout that was last saved for this screen. Ctrl+Z restores your changes.'**
  String get restoreSavedTip;

  /// No description provided for @restoreScreenTip.
  ///
  /// In en, this message translates to:
  /// **'Restore saved layout on {screen}. Restores the layout that was last saved for {screen}. Ctrl+Z restores your changes.'**
  String restoreScreenTip(String screen);

  /// No description provided for @previewExampleTip.
  ///
  /// In en, this message translates to:
  /// **'Preview a picture or video. Lets you pick a picture or video to try in the preview. It is not saved.'**
  String get previewExampleTip;

  /// No description provided for @pictureFitTip.
  ///
  /// In en, this message translates to:
  /// **'Show whole picture. Fits the whole picture inside the screen. Ctrl+Z restores the old size.'**
  String get pictureFitTip;

  /// No description provided for @pictureFillTip.
  ///
  /// In en, this message translates to:
  /// **'Fill screen. Fills the whole screen and crops the edges of the picture. Ctrl+Z restores the old size.'**
  String get pictureFillTip;

  /// No description provided for @resetFrameTip.
  ///
  /// In en, this message translates to:
  /// **'Use the card’s framing. Removes the custom picture size and position on this screen. Ctrl+Z restores them.'**
  String get resetFrameTip;

  /// No description provided for @pictureSizeTip.
  ///
  /// In en, this message translates to:
  /// **'Picture size. Opens the size and position settings of the picture. Nothing changes until you edit them.'**
  String get pictureSizeTip;

  /// No description provided for @textSettingsTip.
  ///
  /// In en, this message translates to:
  /// **'{name}. Opens the font, size and color settings of this text. Nothing changes until you edit them.'**
  String textSettingsTip(String name);

  /// No description provided for @marginsResetTip.
  ///
  /// In en, this message translates to:
  /// **'Reset margins to 5%. Sets all four margins back to 5%. Ctrl+Z restores your values.'**
  String get marginsResetTip;

  /// No description provided for @boldTip.
  ///
  /// In en, this message translates to:
  /// **'Bold. Adds or removes bold for this text. Ctrl+Z undoes it.'**
  String get boldTip;

  /// No description provided for @italicTip.
  ///
  /// In en, this message translates to:
  /// **'Italic. Adds or removes italic for this text. Ctrl+Z undoes it.'**
  String get italicTip;

  /// No description provided for @capsTip.
  ///
  /// In en, this message translates to:
  /// **'Capitals. Shows this text in capital letters or as you typed it. Ctrl+Z undoes it.'**
  String get capsTip;

  /// No description provided for @fontForAllTip.
  ///
  /// In en, this message translates to:
  /// **'Use this font across this screen. Gives every text element on this screen this font. Ctrl+Z restores the old fonts.'**
  String get fontForAllTip;

  /// No description provided for @originalBoxesTip.
  ///
  /// In en, this message translates to:
  /// **'Use the original text boxes. Removes your custom text boxes and layer settings on this screen. Ctrl+Z restores them.'**
  String get originalBoxesTip;

  /// No description provided for @placeTip.
  ///
  /// In en, this message translates to:
  /// **'Position on screen. Opens nine positions for this element. Nothing moves until you pick one.'**
  String get placeTip;

  /// No description provided for @editCardLayoutTip.
  ///
  /// In en, this message translates to:
  /// **'Edit this card’s layout. Opens the layout editor for this card. Nothing changes until you save.'**
  String get editCardLayoutTip;

  /// No description provided for @editPresetTip.
  ///
  /// In en, this message translates to:
  /// **'Edit preset “{name}”. Opens this preset in the layout editor. Nothing changes until you save there.'**
  String editPresetTip(String name);

  /// No description provided for @useAutoTip.
  ///
  /// In en, this message translates to:
  /// **'Use default preset “{name}”. Removes the preset that you chose for this slide. You can choose it again later.'**
  String useAutoTip(String name);

  /// No description provided for @sameChangeTip.
  ///
  /// In en, this message translates to:
  /// **'Apply to matching slides. Gives the matching text boxes on other slides the same position and style. Ctrl+Z restores the old ones.'**
  String get sameChangeTip;

  /// No description provided for @addTextTip.
  ///
  /// In en, this message translates to:
  /// **'Text. Adds a text box to this slide. Ctrl+Z removes it.'**
  String get addTextTip;

  /// No description provided for @addPictureTip.
  ///
  /// In en, this message translates to:
  /// **'Picture. Adds a picture file that you choose to this slide. Ctrl+Z removes it.'**
  String get addPictureTip;

  /// No description provided for @stagePictureTip.
  ///
  /// In en, this message translates to:
  /// **'Picture. Adds a picture file that you choose to this Stage layout. Ctrl+Z removes it.'**
  String get stagePictureTip;

  /// No description provided for @addToStageTip.
  ///
  /// In en, this message translates to:
  /// **'Add. Opens a list of elements to add to this Stage layout. Nothing is added until you pick one.'**
  String get addToStageTip;

  /// No description provided for @discardEditsTip.
  ///
  /// In en, this message translates to:
  /// **'Discard changes. Drops every change that is not applied yet. Ctrl+Z restores them.'**
  String get discardEditsTip;

  /// No description provided for @applyTip.
  ///
  /// In en, this message translates to:
  /// **'Apply. Saves the changes and updates the screens that use them. Undo restores the previous settings.'**
  String get applyTip;

  /// No description provided for @savePresetTip.
  ///
  /// In en, this message translates to:
  /// **'Save preset. Saves your changes to this preset. Screens on air that use it change at once.'**
  String get savePresetTip;

  /// No description provided for @lockAgainTip.
  ///
  /// In en, this message translates to:
  /// **'Lock again. Locks editing during the service. Your unsaved changes stay.'**
  String get lockAgainTip;

  /// No description provided for @presetBackTip.
  ///
  /// In en, this message translates to:
  /// **'Back to preset. Returns to the preset that you were editing. Your changes stay.'**
  String get presetBackTip;

  /// No description provided for @presetDefaultsTip.
  ///
  /// In en, this message translates to:
  /// **'Defaults by content type. Shows which preset each type of content uses by default. Changes there save immediately.'**
  String get presetDefaultsTip;

  /// No description provided for @createCopyTip.
  ///
  /// In en, this message translates to:
  /// **'Create a copy. Saves a copy of this preset under the new name. The original does not change.'**
  String get createCopyTip;

  /// No description provided for @renamePresetTip.
  ///
  /// In en, this message translates to:
  /// **'Rename. Saves the new name for this preset. Its layout does not change.'**
  String get renamePresetTip;

  /// No description provided for @backAskTip.
  ///
  /// In en, this message translates to:
  /// **'{name}. Returns to the previous step. It asks first when you have unsaved changes.'**
  String backAskTip(String name);

  /// No description provided for @saveFirstTip.
  ///
  /// In en, this message translates to:
  /// **'{name}. Save or discard your changes first. Nothing is lost.'**
  String saveFirstTip(String name);

  /// No description provided for @previousVersionsTip.
  ///
  /// In en, this message translates to:
  /// **'Previous versions. Shows the saved older versions of this preset. Nothing changes until you open one and save.'**
  String get previousVersionsTip;

  /// No description provided for @discardPresetTip.
  ///
  /// In en, this message translates to:
  /// **'Discard changes. Drops every unsaved change to this preset. You cannot undo this.'**
  String get discardPresetTip;

  /// No description provided for @keepEditingTip.
  ///
  /// In en, this message translates to:
  /// **'Keep editing. Closes this question and returns to the editor. Your changes stay.'**
  String get keepEditingTip;

  /// No description provided for @discardLeaveTip.
  ///
  /// In en, this message translates to:
  /// **'Discard changes. Drops every unsaved change, then leaves this preset. You cannot undo this.'**
  String get discardLeaveTip;

  /// No description provided for @loadLatestTip.
  ///
  /// In en, this message translates to:
  /// **'Discard changes and reload. Drops your unsaved changes and loads the latest saved preset. You cannot undo this.'**
  String get loadLatestTip;

  /// No description provided for @stageDefaultsTip.
  ///
  /// In en, this message translates to:
  /// **'Stage layout. Shows or hides the Stage layout choices for each type of content. The screens do not change.'**
  String get stageDefaultsTip;

  /// No description provided for @presetDetailsTip.
  ///
  /// In en, this message translates to:
  /// **'Layers and styles. Shows or hides the layer and style settings of this preset. The screens do not change.'**
  String get presetDetailsTip;

  /// No description provided for @screenAudienceTip.
  ///
  /// In en, this message translates to:
  /// **'Audience. Shows the Audience screen in the editor. The screens do not change.'**
  String get screenAudienceTip;

  /// No description provided for @screenBroadcastTip.
  ///
  /// In en, this message translates to:
  /// **'Broadcast. Shows the Broadcast screen in the editor. The screens do not change.'**
  String get screenBroadcastTip;

  /// No description provided for @screenStageTip.
  ///
  /// In en, this message translates to:
  /// **'Stage. Shows the Stage screen in the editor. The screens do not change.'**
  String get screenStageTip;

  /// No description provided for @usePresetStyleTip.
  ///
  /// In en, this message translates to:
  /// **'Use preset text style. Gives this screen the text style and dark band of the preset. Ctrl+Z restores the old style.'**
  String get usePresetStyleTip;

  /// No description provided for @renameDraftTip.
  ///
  /// In en, this message translates to:
  /// **'Rename. Lets you type a new name. The new name takes effect when you select Apply.'**
  String get renameDraftTip;

  /// No description provided for @addPresetTip.
  ///
  /// In en, this message translates to:
  /// **'Add preset. Asks for a name, then saves a copy of this preset. The original does not change.'**
  String get addPresetTip;

  /// No description provided for @loadPresetsTip.
  ///
  /// In en, this message translates to:
  /// **'Reload display presets. Loads the list of presets from the booth again. Nothing else changes.'**
  String get loadPresetsTip;

  /// No description provided for @addOutputTip.
  ///
  /// In en, this message translates to:
  /// **'Add output. Adds an output to the list. The screens do not change until you select Apply.'**
  String get addOutputTip;

  /// No description provided for @addNdiTip.
  ///
  /// In en, this message translates to:
  /// **'Add NDI output. Adds an NDI output to the list. The screens do not change until you select Apply.'**
  String get addNdiTip;

  /// No description provided for @addDisplayTip.
  ///
  /// In en, this message translates to:
  /// **'Add display output. Adds an output for a monitor to the list. The screens do not change until you select Apply.'**
  String get addDisplayTip;

  /// No description provided for @removeOutputTip.
  ///
  /// In en, this message translates to:
  /// **'Remove. Takes this output out of the list when you select Apply. Ctrl+Z restores it.'**
  String get removeOutputTip;

  /// No description provided for @removeOutputBtnTip.
  ///
  /// In en, this message translates to:
  /// **'Remove output. Takes this output out of the list when you select Apply. Ctrl+Z restores it.'**
  String get removeOutputBtnTip;

  /// No description provided for @advancedOutputTip.
  ///
  /// In en, this message translates to:
  /// **'Advanced settings. Shows the width and height for this output. The screens do not change.'**
  String get advancedOutputTip;

  /// No description provided for @advancedAlphaTip.
  ///
  /// In en, this message translates to:
  /// **'Advanced settings. Shows the alpha setting for this output. The screens do not change.'**
  String get advancedAlphaTip;

  /// No description provided for @scrFrameRateTip.
  ///
  /// In en, this message translates to:
  /// **'Frame rate for all outputs. Select the frame rate of the video mixer. The screens change when you select Apply.'**
  String get scrFrameRateTip;

  /// No description provided for @archivedTip.
  ///
  /// In en, this message translates to:
  /// **'{name}. Shows or hides the archived presets. Nothing changes.'**
  String archivedTip(String name);

  /// No description provided for @confirmKeepTip.
  ///
  /// In en, this message translates to:
  /// **'Closes this question. Nothing changes.'**
  String get confirmKeepTip;

  /// No description provided for @renameSaveTip.
  ///
  /// In en, this message translates to:
  /// **'Save name. Saves the new name at the booth. You can rename it again later.'**
  String get renameSaveTip;

  /// No description provided for @renameKeepTip.
  ///
  /// In en, this message translates to:
  /// **'Keep saved name. Closes the editor and drops your draft. The saved name does not change.'**
  String get renameKeepTip;

  /// No description provided for @renameReplaceTip.
  ///
  /// In en, this message translates to:
  /// **'Replace with draft. Saves your draft as the name. The name that is saved now is replaced.'**
  String get renameReplaceTip;

  /// No description provided for @renameRetryTip.
  ///
  /// In en, this message translates to:
  /// **'Retry save. Sends your draft to the booth again. Your draft stays until it is saved.'**
  String get renameRetryTip;

  /// No description provided for @renameSourceTip.
  ///
  /// In en, this message translates to:
  /// **'Use original title. Puts “{name}” in the box. It is not saved until you select Save name.'**
  String renameSourceTip(String name);

  /// No description provided for @readingApplyTip.
  ///
  /// In en, this message translates to:
  /// **'Apply. Saves this manuscript on the card. You can edit it again.'**
  String get readingApplyTip;

  /// No description provided for @readingManuscriptTip.
  ///
  /// In en, this message translates to:
  /// **'PIC manuscript. Opens a box to write the reading for this card. Nothing is saved until you select Apply.'**
  String get readingManuscriptTip;

  /// No description provided for @readingEditTip.
  ///
  /// In en, this message translates to:
  /// **'PIC manuscript. Opens the manuscript so you can edit it. Nothing is saved until you select Apply.'**
  String get readingEditTip;

  /// No description provided for @readingCopyTip.
  ///
  /// In en, this message translates to:
  /// **'Copy text. Copies the manuscript to the clipboard. The card and the screens do not change.'**
  String get readingCopyTip;

  /// No description provided for @readingPrepareTip.
  ///
  /// In en, this message translates to:
  /// **'Prepare slides. Opens the add text step with this manuscript. The card does not change until you add the slides.'**
  String get readingPrepareTip;

  /// No description provided for @frBackTip.
  ///
  /// In en, this message translates to:
  /// **'Back: {step}. Returns to the previous step. Your choices stay.'**
  String frBackTip(String step);

  /// No description provided for @frNextTip.
  ///
  /// In en, this message translates to:
  /// **'Next: {step}. Goes to the next step. Nothing is saved yet.'**
  String frNextTip(String step);

  /// No description provided for @frSaveTip.
  ///
  /// In en, this message translates to:
  /// **'Save settings. Saves your choices on this computer and goes to the last step. You can change them later in Settings.'**
  String get frSaveTip;

  /// No description provided for @frSaveImportTip.
  ///
  /// In en, this message translates to:
  /// **'Save and import. Saves your settings, then imports the library. Your original files do not change.'**
  String get frSaveImportTip;

  /// No description provided for @frRetrySaveTip.
  ///
  /// In en, this message translates to:
  /// **'Retry save. Tries to save your settings again. Your choices stay on this page.'**
  String get frRetrySaveTip;

  /// No description provided for @frStartTip.
  ///
  /// In en, this message translates to:
  /// **'Start myPresenter. Closes this guide and opens the app. Your settings are saved.'**
  String get frStartTip;

  /// No description provided for @frIdentifyTip.
  ///
  /// In en, this message translates to:
  /// **'Identify displays. Shows each display\'s number for 3 seconds. The number covers the picture on that display.'**
  String get frIdentifyTip;

  /// No description provided for @frOperatorHereTip.
  ///
  /// In en, this message translates to:
  /// **'Use display {n} for the operator. Makes display {n} the operator screen. It is saved when you save your settings.'**
  String frOperatorHereTip(int n);

  /// No description provided for @frRemoveOutputTip.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}. Takes this NDI output out of the list. Add it again with Add NDI output.'**
  String frRemoveOutputTip(String name);

  /// No description provided for @frAddNdiTip.
  ///
  /// In en, this message translates to:
  /// **'Add NDI output. Adds one more NDI output to the list. It is saved when you save your settings.'**
  String get frAddNdiTip;

  /// No description provided for @setTestToneTip.
  ///
  /// In en, this message translates to:
  /// **'Play test sound. Plays a short tone on the audio device you chose. People in the room can hear it.'**
  String get setTestToneTip;

  /// No description provided for @setShowTokenTip.
  ///
  /// In en, this message translates to:
  /// **'Show. Shows the token on this screen. Anyone who sees the screen can read it.'**
  String get setShowTokenTip;

  /// No description provided for @setHideTokenTip.
  ///
  /// In en, this message translates to:
  /// **'Hide. Hides the token. The token does not change.'**
  String get setHideTokenTip;

  /// No description provided for @setCopyTip.
  ///
  /// In en, this message translates to:
  /// **'Copy. Copies the token to the clipboard. Share it only with people you trust.'**
  String get setCopyTip;

  /// No description provided for @setCopiedTip.
  ///
  /// In en, this message translates to:
  /// **'Token copied. Copies the token to the clipboard again. Share it only with people you trust.'**
  String get setCopiedTip;

  /// No description provided for @healthRecheckTip.
  ///
  /// In en, this message translates to:
  /// **'Recheck system. Checks the booth again and updates this list. Nothing on the screens changes.'**
  String get healthRecheckTip;

  /// No description provided for @healthSafeFixesTip.
  ///
  /// In en, this message translates to:
  /// **'Apply safe fixes ({n}). Applies every safe fix in this list. Live outputs and the stream do not change.'**
  String healthSafeFixesTip(int n);

  /// No description provided for @healthFixTip.
  ///
  /// In en, this message translates to:
  /// **'Apply fix. Applies the fix that is described here. If you can reverse the fix, Undo appears.'**
  String get healthFixTip;

  /// No description provided for @healthUndoTip.
  ///
  /// In en, this message translates to:
  /// **'Undo. Restores the setting that this fix changed.'**
  String get healthUndoTip;

  /// No description provided for @healthShowStepsTip.
  ///
  /// In en, this message translates to:
  /// **'Show steps. Shows the steps that you do yourself to fix this. Nothing changes.'**
  String get healthShowStepsTip;

  /// No description provided for @healthHideStepsTip.
  ///
  /// In en, this message translates to:
  /// **'Hide steps. Hides the steps. Nothing changes.'**
  String get healthHideStepsTip;

  /// No description provided for @signalPathTip.
  ///
  /// In en, this message translates to:
  /// **'Signal path. Shows or hides the NDI readings for this source. Nothing changes.'**
  String get signalPathTip;

  /// No description provided for @signalTestTip.
  ///
  /// In en, this message translates to:
  /// **'Test NDI in Preview. Two numbered frames replace the picture on the input for up to two seconds. Keep the input in OBS Preview, not in Program.'**
  String get signalTestTip;

  /// No description provided for @signalTestingTip.
  ///
  /// In en, this message translates to:
  /// **'Checking both frames… The test frames are on the input now. Wait for the result.'**
  String get signalTestingTip;

  /// No description provided for @signalCaptureTip.
  ///
  /// In en, this message translates to:
  /// **'Preview OBS Program. Takes one picture of the OBS Program output and shows it below. The screens do not change.'**
  String get signalCaptureTip;

  /// No description provided for @helpPracticeTip.
  ///
  /// In en, this message translates to:
  /// **'5-minute practice. Opens a sample service with sample slides. Nothing goes to the room or the stream.'**
  String get helpPracticeTip;

  /// No description provided for @helpAskTip.
  ///
  /// In en, this message translates to:
  /// **'Ask. Sends your question to the assistant. The assistant only proposes changes. Nothing changes until you select Run.'**
  String get helpAskTip;

  /// No description provided for @helpNewTip.
  ///
  /// In en, this message translates to:
  /// **'New conversation. Clears this conversation. An open proposal is dropped and not run.'**
  String get helpNewTip;

  /// No description provided for @helpKeepCardTip.
  ///
  /// In en, this message translates to:
  /// **'Cancel. Keeps the card in the rundown. Nothing changes.'**
  String get helpKeepCardTip;

  /// No description provided for @helpRunConfirmTip.
  ///
  /// In en, this message translates to:
  /// **'Run. Asks you to confirm first. This proposal removes a card from the rundown.'**
  String get helpRunConfirmTip;

  /// No description provided for @helpRemoveCardTip.
  ///
  /// In en, this message translates to:
  /// **'Remove card. Runs the proposal and removes the card from the rundown. Select Cancel to keep it.'**
  String get helpRemoveCardTip;

  /// No description provided for @helpCancelTip.
  ///
  /// In en, this message translates to:
  /// **'Cancel. Drops this proposal without running it. Nothing changes.'**
  String get helpCancelTip;

  /// No description provided for @helpPageTip.
  ///
  /// In en, this message translates to:
  /// **'{title}. Opens this guide page. Nothing changes.'**
  String helpPageTip(String title);

  /// No description provided for @helpOtherTip.
  ///
  /// In en, this message translates to:
  /// **'Other problems. Returns to the list of problems. An open fix is dropped and not run.'**
  String get helpOtherTip;

  /// No description provided for @helpAskAssistantTip.
  ///
  /// In en, this message translates to:
  /// **'Ask the assistant. Sends this problem to the assistant. The assistant only proposes a fix. You decide whether to run it.'**
  String get helpAskAssistantTip;

  /// No description provided for @canvaEarlierTip.
  ///
  /// In en, this message translates to:
  /// **'Previous page. Shows the previous page of this Canva design. Nothing is imported yet.'**
  String get canvaEarlierTip;

  /// No description provided for @canvaLaterTip.
  ///
  /// In en, this message translates to:
  /// **'Next page. Shows the next page of this Canva design. Nothing is imported yet.'**
  String get canvaLaterTip;

  /// No description provided for @checkReplaceBackgroundTip.
  ///
  /// In en, this message translates to:
  /// **'Replace background. Opens the library to choose a new background. Every card that uses the missing file gets it.'**
  String get checkReplaceBackgroundTip;

  /// No description provided for @checkReplaceFileTip.
  ///
  /// In en, this message translates to:
  /// **'Replace file. Opens the library to choose another file. Every card that uses the missing file gets it.'**
  String get checkReplaceFileTip;

  /// No description provided for @checkFindFileTip.
  ///
  /// In en, this message translates to:
  /// **'Find file… Opens a file chooser. Every card that uses the missing file gets the file that you choose.'**
  String get checkFindFileTip;

  /// No description provided for @mediaChangeLinkTip.
  ///
  /// In en, this message translates to:
  /// **'Change link. Returns to the link box. Nothing is imported.'**
  String get mediaChangeLinkTip;

  /// No description provided for @canvaCheckCloseTip.
  ///
  /// In en, this message translates to:
  /// **'Close. Closes this window and stops the check. Nothing is imported.'**
  String get canvaCheckCloseTip;

  /// No description provided for @driveBackgroundTip.
  ///
  /// In en, this message translates to:
  /// **'Continue in background. Closes this window while the import goes on. Find the file in the library when it finishes.'**
  String get driveBackgroundTip;

  /// No description provided for @canvaPagesCheckTip.
  ///
  /// In en, this message translates to:
  /// **'Check pages. Reads the Canva link and shows its pages. Nothing is imported yet.'**
  String get canvaPagesCheckTip;

  /// No description provided for @driveImportGoTip.
  ///
  /// In en, this message translates to:
  /// **'Import. Gets the file from Google Drive and puts it in the library. Your file in Google Drive does not change.'**
  String get driveImportGoTip;

  /// No description provided for @canvaImportVideoTip.
  ///
  /// In en, this message translates to:
  /// **'Import video. Gets this page as a video and puts it in the library. Your Canva design does not change.'**
  String get canvaImportVideoTip;

  /// No description provided for @canvaImportPosterTip.
  ///
  /// In en, this message translates to:
  /// **'Import poster. Gets this page as a picture and puts it in the library. Your Canva design does not change.'**
  String get canvaImportPosterTip;

  /// No description provided for @canvaBackgroundTip.
  ///
  /// In en, this message translates to:
  /// **'Continue in background. Closes this panel while Canva keeps preparing the slides. Select Canva again to see the progress.'**
  String get canvaBackgroundTip;

  /// No description provided for @importDoneTip.
  ///
  /// In en, this message translates to:
  /// **'Done. Closes this panel. The imported slides stay in the library.'**
  String get importDoneTip;

  /// No description provided for @importChooseTip.
  ///
  /// In en, this message translates to:
  /// **'Choose… Opens a file chooser for a PDF or PowerPoint file. Nothing is imported until you select Import.'**
  String get importChooseTip;

  /// No description provided for @importDriveTip.
  ///
  /// In en, this message translates to:
  /// **'Google Drive. Switches to a link box for a file on Google Drive. Nothing is imported yet.'**
  String get importDriveTip;

  /// No description provided for @importCanvaTip.
  ///
  /// In en, this message translates to:
  /// **'Canva. Switches to a link box for a Canva design. Nothing is imported yet.'**
  String get importCanvaTip;

  /// No description provided for @importLibraryTip.
  ///
  /// In en, this message translates to:
  /// **'{name}. Saves the imported file in the library {name}. Nothing is imported yet.'**
  String importLibraryTip(String name);

  /// No description provided for @importPrepareTip.
  ///
  /// In en, this message translates to:
  /// **'Prepare slides. Reads the Canva link and builds slides in the library. Your Canva design does not change.'**
  String get importPrepareTip;

  /// No description provided for @importGoTip.
  ///
  /// In en, this message translates to:
  /// **'Import. Converts the file into slides and saves them in the library. The original file does not change.'**
  String get importGoTip;

  /// No description provided for @planImportTip.
  ///
  /// In en, this message translates to:
  /// **'Import presentation… Opens the import panel for a PDF, a PowerPoint file or a link. Nothing is imported until you start it.'**
  String get planImportTip;

  /// No description provided for @planAllTip.
  ///
  /// In en, this message translates to:
  /// **'All. Lists the presentations of every library. Nothing changes.'**
  String get planAllTip;

  /// No description provided for @planLibraryTip.
  ///
  /// In en, this message translates to:
  /// **'{name}. Lists only the presentations of this library. Nothing changes.'**
  String planLibraryTip(String name);

  /// No description provided for @planLibraryMenuTip.
  ///
  /// In en, this message translates to:
  /// **'{name}. Opens the list of libraries. Choose one to filter the results.'**
  String planLibraryMenuTip(String name);

  /// No description provided for @planAddHitTip.
  ///
  /// In en, this message translates to:
  /// **'Add. Adds this item to the rundown after the selected card. The screens do not change.'**
  String get planAddHitTip;

  /// No description provided for @planAddSectionTip.
  ///
  /// In en, this message translates to:
  /// **'Add segment. Opens a row to type the segment name. Nothing is added until you press Enter.'**
  String get planAddSectionTip;

  /// No description provided for @planAddNoteTip.
  ///
  /// In en, this message translates to:
  /// **'Add Stage note. Opens a row to type a note for the Stage screen. Nothing is added until you press Enter.'**
  String get planAddNoteTip;

  /// No description provided for @planCheckTip.
  ///
  /// In en, this message translates to:
  /// **'Readiness. Checks this rundown for missing files and slide problems. The rundown does not change.'**
  String get planCheckTip;

  /// No description provided for @planEveryGroupTip.
  ///
  /// In en, this message translates to:
  /// **'Lyric order without repeats. Plays every section of the song once on this card. Other cards do not change.'**
  String get planEveryGroupTip;

  /// No description provided for @planArrangementDefaultTip.
  ///
  /// In en, this message translates to:
  /// **'{name} (song default). Uses the song order from the library on this card. Other cards do not change.'**
  String planArrangementDefaultTip(String name);

  /// No description provided for @planArrangementTip.
  ///
  /// In en, this message translates to:
  /// **'{name}. Uses this song order on this card only. The song in the library does not change.'**
  String planArrangementTip(String name);

  /// No description provided for @moveShowTip.
  ///
  /// In en, this message translates to:
  /// **'Show. Shows the recovery code on this screen. Anyone who sees the screen can read it.'**
  String get moveShowTip;

  /// No description provided for @moveHideTip.
  ///
  /// In en, this message translates to:
  /// **'Hide. Hides the recovery code. The code does not change.'**
  String get moveHideTip;

  /// No description provided for @moveCopyTip.
  ///
  /// In en, this message translates to:
  /// **'Copy. Copies the code to the clipboard. Share it only with people you trust.'**
  String get moveCopyTip;

  /// No description provided for @moveCopiedTip.
  ///
  /// In en, this message translates to:
  /// **'Copied. Copies the code to the clipboard again. Share it only with people you trust.'**
  String get moveCopiedTip;

  /// No description provided for @movePauseTip.
  ///
  /// In en, this message translates to:
  /// **'Pause. Pauses cloud backup on this computer. Select Resume sync to start it again.'**
  String get movePauseTip;

  /// No description provided for @moveResumeTip.
  ///
  /// In en, this message translates to:
  /// **'Resume sync. Starts cloud backup again on this computer. Nothing is deleted.'**
  String get moveResumeTip;

  /// No description provided for @moveLoginTip.
  ///
  /// In en, this message translates to:
  /// **'Check Login Items. Opens the Login Items settings of macOS. Allow myPresenter there so that sync can run.'**
  String get moveLoginTip;

  /// No description provided for @moveSyncTip.
  ///
  /// In en, this message translates to:
  /// **'Sync now. Copies text, settings and media for the selected service to the cloud backup. Files on this computer do not change.'**
  String get moveSyncTip;

  /// No description provided for @moveCancelTip.
  ///
  /// In en, this message translates to:
  /// **'Cancel. Stops the transfer that is running. Nothing is deleted from the old computer.'**
  String get moveCancelTip;

  /// No description provided for @moveBrowseTip.
  ///
  /// In en, this message translates to:
  /// **'Browse. Opens a folder chooser. Nothing is copied yet.'**
  String get moveBrowseTip;

  /// No description provided for @moveBackTip.
  ///
  /// In en, this message translates to:
  /// **'Back. Returns to the list of methods. Nothing is copied.'**
  String get moveBackTip;

  /// No description provided for @moveAcceptTip.
  ///
  /// In en, this message translates to:
  /// **'Restore on this computer. Copies the booth from the old computer to this one. The old computer keeps its files.'**
  String get moveAcceptTip;

  /// No description provided for @moveBeginTip.
  ///
  /// In en, this message translates to:
  /// **'Start transfer. Copies this booth to the new computer by the method you chose. Your files here stay as they are.'**
  String get moveBeginTip;

  /// No description provided for @moveRoutineTip.
  ///
  /// In en, this message translates to:
  /// **'Routine cloud backup. Switches to restoring from the routine cloud backup. Nothing is restored yet.'**
  String get moveRoutineTip;

  /// No description provided for @moveTextTip.
  ///
  /// In en, this message translates to:
  /// **'Restore text and settings only. Switches to restoring lyrics, liturgy, rundowns and settings only. Nothing is restored yet.'**
  String get moveTextTip;

  /// No description provided for @moveLanguageTip.
  ///
  /// In en, this message translates to:
  /// **'Language and library. Returns to the first step of the setup. Nothing is restored yet.'**
  String get moveLanguageTip;

  /// No description provided for @moveRestartTip.
  ///
  /// In en, this message translates to:
  /// **'Restart myPresenter. Closes myPresenter now. Open it again to check displays, NDI and audio.'**
  String get moveRestartTip;

  /// No description provided for @boothDisconnectTip.
  ///
  /// In en, this message translates to:
  /// **'Disconnect. Asks first, then ends this device\'s access to this booth. The screens do not change.'**
  String get boothDisconnectTip;

  /// No description provided for @boothCopyIdTip.
  ///
  /// In en, this message translates to:
  /// **'Copy. Copies the access ID to the clipboard. Nothing else changes.'**
  String get boothCopyIdTip;

  /// No description provided for @boothCopiedIdTip.
  ///
  /// In en, this message translates to:
  /// **'ID copied. Copies the access ID to the clipboard again. Nothing else changes.'**
  String get boothCopiedIdTip;

  /// No description provided for @boothShowPasscodeTip.
  ///
  /// In en, this message translates to:
  /// **'Show. Shows the passcode on this screen. Anyone who sees the screen can read it.'**
  String get boothShowPasscodeTip;

  /// No description provided for @boothHidePasscodeTip.
  ///
  /// In en, this message translates to:
  /// **'Hide. Hides the passcode. The passcode does not change.'**
  String get boothHidePasscodeTip;

  /// No description provided for @boothMoreHistoryTip.
  ///
  /// In en, this message translates to:
  /// **'Show all sessions. Lists every remote session in the history. Nothing changes.'**
  String get boothMoreHistoryTip;

  /// No description provided for @boothLessHistoryTip.
  ///
  /// In en, this message translates to:
  /// **'Show recent sessions. Lists only the six newest sessions. Nothing changes.'**
  String get boothLessHistoryTip;

  /// No description provided for @siteCopyTip.
  ///
  /// In en, this message translates to:
  /// **'Copy link. Copies the website address to the clipboard. Nothing else changes.'**
  String get siteCopyTip;

  /// No description provided for @siteCopiedTip.
  ///
  /// In en, this message translates to:
  /// **'Link copied. Copies the website address to the clipboard again. Nothing else changes.'**
  String get siteCopiedTip;

  /// No description provided for @lockUnlockTip.
  ///
  /// In en, this message translates to:
  /// **'Lets you edit during the service. Select Lock again to stop editing.'**
  String get lockUnlockTip;

  /// No description provided for @setDiscardTip.
  ///
  /// In en, this message translates to:
  /// **'Discard changes. Drops the changes that wait for Apply. You cannot get them back.'**
  String get setDiscardTip;

  /// No description provided for @setApplyTip.
  ///
  /// In en, this message translates to:
  /// **'Apply. Saves the waiting changes and applies them to the booth now. Audio and connections can change during a service.'**
  String get setApplyTip;

  /// No description provided for @setImportTip.
  ///
  /// In en, this message translates to:
  /// **'Import from ProPresenter. Asks first, then replaces the current library. The booth saves a backup first and the current slide stays on air.'**
  String get setImportTip;

  /// No description provided for @setBackupSettingsTip.
  ///
  /// In en, this message translates to:
  /// **'Backup settings. Shows or hides the backup folder and the number of backups to keep. Nothing changes.'**
  String get setBackupSettingsTip;

  /// No description provided for @setRestoreTip.
  ///
  /// In en, this message translates to:
  /// **'Restore library. Asks first, then replaces the current library with this backup. The booth saves a backup of the current library first.'**
  String get setRestoreTip;

  /// No description provided for @setAllBackupsTip.
  ///
  /// In en, this message translates to:
  /// **'Show all backups. Lists every saved backup. Nothing changes.'**
  String get setAllBackupsTip;

  /// No description provided for @setFewerBackupsTip.
  ///
  /// In en, this message translates to:
  /// **'Show latest four. Lists only the four newest backups. Nothing changes.'**
  String get setFewerBackupsTip;

  /// No description provided for @standbyChooseTip.
  ///
  /// In en, this message translates to:
  /// **'Select picture. Opens a file chooser. The picture you choose becomes the logo on the screens. It is saved at once.'**
  String get standbyChooseTip;

  /// No description provided for @standbyReplaceTip.
  ///
  /// In en, this message translates to:
  /// **'Replace… Opens a file chooser. The picture you choose replaces the logo on the screens. It is saved at once.'**
  String get standbyReplaceTip;

  /// No description provided for @standbyUseBlackTip.
  ///
  /// In en, this message translates to:
  /// **'Use black. Removes the logo picture and uses a black screen. The picture file stays in the library.'**
  String get standbyUseBlackTip;

  /// No description provided for @setResetShortcutsTip.
  ///
  /// In en, this message translates to:
  /// **'Restore defaults. Turns the mode shortcut and the letter keys back on. Other settings do not change.'**
  String get setResetShortcutsTip;

  /// No description provided for @setResetAppearanceTip.
  ///
  /// In en, this message translates to:
  /// **'Restore defaults. Sets the text size to System and sets the contrast and motion options to off. Only the operator window changes.'**
  String get setResetAppearanceTip;

  /// No description provided for @setNewTokenTip.
  ///
  /// In en, this message translates to:
  /// **'Replace token. Asks first, then makes a new API token. Apps that use the old token disconnect.'**
  String get setNewTokenTip;

  /// No description provided for @restartToUpdateTip.
  ///
  /// In en, this message translates to:
  /// **'Restart to update. Closes myPresenter and opens it again with the new version. During a service it asks first.'**
  String get restartToUpdateTip;

  /// No description provided for @setCheckUpdatesTip.
  ///
  /// In en, this message translates to:
  /// **'Check for updates. Asks the update server if a new version exists. A new version is installed only when you restart.'**
  String get setCheckUpdatesTip;

  /// No description provided for @discardPresetEditsTip.
  ///
  /// In en, this message translates to:
  /// **'Discard changes. Drops every change to this preset that is not applied yet. You cannot undo this.'**
  String get discardPresetEditsTip;

  /// No description provided for @fontsOurs.
  ///
  /// In en, this message translates to:
  /// **'myPresenter fonts'**
  String get fontsOurs;

  /// No description provided for @fontsSystem.
  ///
  /// In en, this message translates to:
  /// **'On this computer'**
  String get fontsSystem;

  /// No description provided for @fontsUsed.
  ///
  /// In en, this message translates to:
  /// **'Used in your library'**
  String get fontsUsed;

  /// No description provided for @fontsLyrics.
  ///
  /// In en, this message translates to:
  /// **'Lyrics'**
  String get fontsLyrics;

  /// No description provided for @fontsTitles.
  ///
  /// In en, this message translates to:
  /// **'Titles'**
  String get fontsTitles;

  /// No description provided for @fontsVerses.
  ///
  /// In en, this message translates to:
  /// **'Verses and quotes'**
  String get fontsVerses;

  /// No description provided for @fontsMissing.
  ///
  /// In en, this message translates to:
  /// **'Not on this computer'**
  String get fontsMissing;

  /// No description provided for @fontsUsedMissing.
  ///
  /// In en, this message translates to:
  /// **'Used, not on this computer'**
  String get fontsUsedMissing;

  /// No description provided for @fontsSample.
  ///
  /// In en, this message translates to:
  /// **'Grace and peace to you'**
  String get fontsSample;

  /// No description provided for @fontsTab.
  ///
  /// In en, this message translates to:
  /// **'{name} ({count})'**
  String fontsTab(String name, int count);

  /// No description provided for @fontPickerTip.
  ///
  /// In en, this message translates to:
  /// **'Font. Opens a list of fonts with a sample of this text. The text changes only when you select a font.'**
  String get fontPickerTip;

  /// No description provided for @fontsOursTip.
  ///
  /// In en, this message translates to:
  /// **'myPresenter fonts. Shows the fonts that your library uses, then the fonts that come with myPresenter. The fonts of myPresenter look the same on all booths.'**
  String get fontsOursTip;

  /// No description provided for @fontsSystemTip.
  ///
  /// In en, this message translates to:
  /// **'On this computer. Shows the fonts on the booth computer. Another booth can show a different font.'**
  String get fontsSystemTip;

  /// No description provided for @bgLibrary.
  ///
  /// In en, this message translates to:
  /// **'Backgrounds'**
  String get bgLibrary;

  /// No description provided for @bgOpenTip.
  ///
  /// In en, this message translates to:
  /// **'Background. Opens all backgrounds with a moving preview. Nothing changes until you choose one.'**
  String get bgOpenTip;

  /// No description provided for @bgFind.
  ///
  /// In en, this message translates to:
  /// **'Find a background: cross, snow, blue'**
  String get bgFind;

  /// No description provided for @bgFindShort.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get bgFindShort;

  /// No description provided for @bgCategory.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get bgCategory;

  /// No description provided for @bgAll.
  ///
  /// In en, this message translates to:
  /// **'All backgrounds'**
  String get bgAll;

  /// No description provided for @bgAllShort.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get bgAllShort;

  /// No description provided for @bgChurch.
  ///
  /// In en, this message translates to:
  /// **'Made by your church'**
  String get bgChurch;

  /// No description provided for @bgChurchYear.
  ///
  /// In en, this message translates to:
  /// **'Church year'**
  String get bgChurchYear;

  /// No description provided for @bgThemes.
  ///
  /// In en, this message translates to:
  /// **'Themes and patterns'**
  String get bgThemes;

  /// No description provided for @bgNow.
  ///
  /// In en, this message translates to:
  /// **'now'**
  String get bgNow;

  /// No description provided for @bgTomorrow.
  ///
  /// In en, this message translates to:
  /// **'tomorrow'**
  String get bgTomorrow;

  /// No description provided for @bgInDays.
  ///
  /// In en, this message translates to:
  /// **'in {days} days'**
  String bgInDays(int days);

  /// No description provided for @bgClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get bgClose;

  /// No description provided for @bgCloseTip.
  ///
  /// In en, this message translates to:
  /// **'Close. Closes this window. Nothing changes.'**
  String get bgCloseTip;

  /// No description provided for @bgMake.
  ///
  /// In en, this message translates to:
  /// **'Make a background'**
  String get bgMake;

  /// No description provided for @bgMakeTip.
  ///
  /// In en, this message translates to:
  /// **'Make a background. Opens the background maker. The screens do not change.'**
  String get bgMakeTip;

  /// No description provided for @bgEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get bgEdit;

  /// No description provided for @bgEditTip.
  ///
  /// In en, this message translates to:
  /// **'Edit. Opens this background in the maker. The songs that use it change when you save.'**
  String get bgEditTip;

  /// No description provided for @bgMakeFrom.
  ///
  /// In en, this message translates to:
  /// **'Make your own from this'**
  String get bgMakeFrom;

  /// No description provided for @bgMakeFromTip.
  ///
  /// In en, this message translates to:
  /// **'Make your own from this. Opens a copy in the maker. This background does not change.'**
  String get bgMakeFromTip;

  /// No description provided for @bgDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get bgDelete;

  /// No description provided for @bgDeleteTip.
  ///
  /// In en, this message translates to:
  /// **'Delete. Removes this background from the library. Ctrl+Z restores it.'**
  String get bgDeleteTip;

  /// No description provided for @bgDeleted.
  ///
  /// In en, this message translates to:
  /// **'Deleted: {name}'**
  String bgDeleted(String name);

  /// No description provided for @bgPickHint.
  ///
  /// In en, this message translates to:
  /// **'Click a background to use it. Hold the pointer on one to see it move.'**
  String get bgPickHint;

  /// No description provided for @bgLibraryHint.
  ///
  /// In en, this message translates to:
  /// **'To use this background, open a song card in the rundown and select Background.'**
  String get bgLibraryHint;

  /// No description provided for @bgVerse.
  ///
  /// In en, this message translates to:
  /// **'Verse'**
  String get bgVerse;

  /// No description provided for @bgChorus.
  ///
  /// In en, this message translates to:
  /// **'Chorus'**
  String get bgChorus;

  /// No description provided for @bgBridge.
  ///
  /// In en, this message translates to:
  /// **'Bridge'**
  String get bgBridge;

  /// No description provided for @bgPartTip.
  ///
  /// In en, this message translates to:
  /// **'Part of the song. Shows how the background looks in this part. Only this preview changes.'**
  String get bgPartTip;

  /// No description provided for @bgPlay.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get bgPlay;

  /// No description provided for @bgPlayTip.
  ///
  /// In en, this message translates to:
  /// **'Play. Starts the motion in this preview. The screens do not change.'**
  String get bgPlayTip;

  /// No description provided for @bgPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get bgPause;

  /// No description provided for @bgPauseTip.
  ///
  /// In en, this message translates to:
  /// **'Pause. Stops the motion in this preview. The screens do not change.'**
  String get bgPauseTip;

  /// No description provided for @bgWordsVerse.
  ///
  /// In en, this message translates to:
  /// **'To God be the glory,\ngreat things He has done'**
  String get bgWordsVerse;

  /// No description provided for @bgWordsChorus.
  ///
  /// In en, this message translates to:
  /// **'Praise the Lord, praise the Lord,\nlet the earth hear His voice'**
  String get bgWordsChorus;

  /// No description provided for @bgWordsBridge.
  ///
  /// In en, this message translates to:
  /// **'O come to the Father\nthrough Jesus the Son'**
  String get bgWordsBridge;

  /// No description provided for @bgName.
  ///
  /// In en, this message translates to:
  /// **'Name of this background'**
  String get bgName;

  /// No description provided for @bgUntitled.
  ///
  /// In en, this message translates to:
  /// **'New background'**
  String get bgUntitled;

  /// No description provided for @bgStateNew.
  ///
  /// In en, this message translates to:
  /// **'Not saved yet'**
  String get bgStateNew;

  /// No description provided for @bgStateChanged.
  ///
  /// In en, this message translates to:
  /// **'Changes not saved'**
  String get bgStateChanged;

  /// No description provided for @bgStateSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get bgStateSaved;

  /// No description provided for @bgLeaveTip.
  ///
  /// In en, this message translates to:
  /// **'Back to backgrounds. Closes the maker. It asks first when you have unsaved changes.'**
  String get bgLeaveTip;

  /// No description provided for @bgLeaveTitle.
  ///
  /// In en, this message translates to:
  /// **'Close without saving?'**
  String get bgLeaveTitle;

  /// No description provided for @bgLeaveBody.
  ///
  /// In en, this message translates to:
  /// **'Your changes to this background will be lost.'**
  String get bgLeaveBody;

  /// No description provided for @bgLeaveKeep.
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get bgLeaveKeep;

  /// No description provided for @bgLeaveAct.
  ///
  /// In en, this message translates to:
  /// **'Discard changes'**
  String get bgLeaveAct;

  /// No description provided for @bgUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get bgUndo;

  /// No description provided for @bgUndoTip.
  ///
  /// In en, this message translates to:
  /// **'Undo (Ctrl+Z). Cancels the last change in this background. Ctrl+Y restores the change.'**
  String get bgUndoTip;

  /// No description provided for @bgRedo.
  ///
  /// In en, this message translates to:
  /// **'Redo'**
  String get bgRedo;

  /// No description provided for @bgRedoTip.
  ///
  /// In en, this message translates to:
  /// **'Redo (Ctrl+Y). Restores the change that you removed with Undo.'**
  String get bgRedoTip;

  /// No description provided for @bgVary.
  ///
  /// In en, this message translates to:
  /// **'Variations'**
  String get bgVary;

  /// No description provided for @bgVaryTip.
  ///
  /// In en, this message translates to:
  /// **'Variations. Shows 18 other versions of this background. Nothing changes until you choose one.'**
  String get bgVaryTip;

  /// No description provided for @bgSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get bgSave;

  /// No description provided for @bgSaveTip.
  ///
  /// In en, this message translates to:
  /// **'Save (Ctrl+S). Keeps this background in your library. The songs that use it change too.'**
  String get bgSaveTip;

  /// No description provided for @bgSaveUse.
  ///
  /// In en, this message translates to:
  /// **'Save and use'**
  String get bgSaveUse;

  /// No description provided for @bgSaveUseTip.
  ///
  /// In en, this message translates to:
  /// **'Save and use. Keeps this background in your library and uses it here. Then the maker closes.'**
  String get bgSaveUseTip;

  /// No description provided for @bgSaved.
  ///
  /// In en, this message translates to:
  /// **'“{name}” saved'**
  String bgSaved(String name);

  /// No description provided for @bgNoPreview.
  ///
  /// In en, this message translates to:
  /// **'The moving preview works only on the booth computer. Your changes and Save still work here.'**
  String get bgNoPreview;

  /// No description provided for @bgPeek.
  ///
  /// In en, this message translates to:
  /// **'Preview: {name}'**
  String bgPeek(String name);

  /// No description provided for @bgWords.
  ///
  /// In en, this message translates to:
  /// **'Example lyrics'**
  String get bgWords;

  /// No description provided for @bgWordsTip.
  ///
  /// In en, this message translates to:
  /// **'Example lyrics. Shows or hides example words on this preview. The background does not change.'**
  String get bgWordsTip;

  /// No description provided for @bgFull.
  ///
  /// In en, this message translates to:
  /// **'Full screen'**
  String get bgFull;

  /// No description provided for @bgFullTip.
  ///
  /// In en, this message translates to:
  /// **'Full screen. Shows only the preview. Esc returns to the settings.'**
  String get bgFullTip;

  /// No description provided for @bgFullOff.
  ///
  /// In en, this message translates to:
  /// **'Close full screen'**
  String get bgFullOff;

  /// No description provided for @bgFullOffTip.
  ///
  /// In en, this message translates to:
  /// **'Close full screen (Esc). Returns to the settings. Nothing changes.'**
  String get bgFullOffTip;

  /// No description provided for @bgLayers.
  ///
  /// In en, this message translates to:
  /// **'Layers'**
  String get bgLayers;

  /// No description provided for @bgFilters.
  ///
  /// In en, this message translates to:
  /// **'Filters'**
  String get bgFilters;

  /// No description provided for @bgColours.
  ///
  /// In en, this message translates to:
  /// **'Colors'**
  String get bgColours;

  /// No description provided for @bgOwnColours.
  ///
  /// In en, this message translates to:
  /// **'Your colors'**
  String get bgOwnColours;

  /// No description provided for @bgColoursTip.
  ///
  /// In en, this message translates to:
  /// **'Colors. Opens the colors of this background. Nothing changes until you change a setting.'**
  String get bgColoursTip;

  /// No description provided for @bgWhole.
  ///
  /// In en, this message translates to:
  /// **'Whole background'**
  String get bgWhole;

  /// No description provided for @bgWholeName.
  ///
  /// In en, this message translates to:
  /// **'Light and motion'**
  String get bgWholeName;

  /// No description provided for @bgWholeTip.
  ///
  /// In en, this message translates to:
  /// **'Light, motion. Opens the settings for the whole background. Nothing changes until you change a setting.'**
  String get bgWholeTip;

  /// No description provided for @bgNodeTip.
  ///
  /// In en, this message translates to:
  /// **'{name}. Opens the settings of this part. Drag it to change the order.'**
  String bgNodeTip(String name);

  /// No description provided for @bgWorkTip.
  ///
  /// In en, this message translates to:
  /// **'{name}. Opens the settings of this picture. Layers and filters go over it.'**
  String bgWorkTip(String name);

  /// No description provided for @bgAddLayer.
  ///
  /// In en, this message translates to:
  /// **'Add a layer'**
  String get bgAddLayer;

  /// No description provided for @bgAddLayerTip.
  ///
  /// In en, this message translates to:
  /// **'Add a layer. Shows the patterns and objects that you can add. Nothing changes until you choose one.'**
  String get bgAddLayerTip;

  /// No description provided for @bgAddFilter.
  ///
  /// In en, this message translates to:
  /// **'Add a filter'**
  String get bgAddFilter;

  /// No description provided for @bgAddFilterTip.
  ///
  /// In en, this message translates to:
  /// **'Add a filter. Shows the filters for the whole picture. Nothing changes until you choose one.'**
  String get bgAddFilterTip;

  /// No description provided for @bgMostTip.
  ///
  /// In en, this message translates to:
  /// **'Add. This background has all {most} already. Remove one first.'**
  String bgMostTip(int most);

  /// No description provided for @bgSwapLayer.
  ///
  /// In en, this message translates to:
  /// **'Replace this layer'**
  String get bgSwapLayer;

  /// No description provided for @bgSwapFilter.
  ///
  /// In en, this message translates to:
  /// **'Replace this filter'**
  String get bgSwapFilter;

  /// No description provided for @bgSwap.
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get bgSwap;

  /// No description provided for @bgSwapLayerTip.
  ///
  /// In en, this message translates to:
  /// **'Replace. Shows other patterns and objects for this layer. Its position and colors stay.'**
  String get bgSwapLayerTip;

  /// No description provided for @bgSwapFilterTip.
  ///
  /// In en, this message translates to:
  /// **'Replace. Shows other filters for this position. Nothing changes until you choose one.'**
  String get bgSwapFilterTip;

  /// No description provided for @bgStartFrom.
  ///
  /// In en, this message translates to:
  /// **'Start from'**
  String get bgStartFrom;

  /// No description provided for @bgObjects.
  ///
  /// In en, this message translates to:
  /// **'Objects'**
  String get bgObjects;

  /// No description provided for @bgThreePictures.
  ///
  /// In en, this message translates to:
  /// **'This background already has three objects or pictures. Remove one to add another.'**
  String get bgThreePictures;

  /// No description provided for @bgShelfClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get bgShelfClose;

  /// No description provided for @bgShelfCloseTip.
  ///
  /// In en, this message translates to:
  /// **'Close (Esc). Shows the ready backgrounds again. Your work stays.'**
  String get bgShelfCloseTip;

  /// No description provided for @bgApart.
  ///
  /// In en, this message translates to:
  /// **'Difference'**
  String get bgApart;

  /// No description provided for @bgApartTip.
  ///
  /// In en, this message translates to:
  /// **'Difference. A low value stays near this background. A high value goes further away.'**
  String get bgApartTip;

  /// No description provided for @bgAgain.
  ///
  /// In en, this message translates to:
  /// **'New set'**
  String get bgAgain;

  /// No description provided for @bgAgainTip.
  ///
  /// In en, this message translates to:
  /// **'New set. Makes 18 new versions. Your background does not change.'**
  String get bgAgainTip;

  /// No description provided for @bgVariation.
  ///
  /// In en, this message translates to:
  /// **'Version {n}'**
  String bgVariation(int n);

  /// No description provided for @bgLayerOf.
  ///
  /// In en, this message translates to:
  /// **'Layer {n} of {total}'**
  String bgLayerOf(int n, int total);

  /// No description provided for @bgFilterOf.
  ///
  /// In en, this message translates to:
  /// **'Filter {n} of {total}'**
  String bgFilterOf(int n, int total);

  /// No description provided for @bgHide.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get bgHide;

  /// No description provided for @bgHideTip.
  ///
  /// In en, this message translates to:
  /// **'Hide. The background does not show this part. Select again to show it.'**
  String get bgHideTip;

  /// No description provided for @bgShow.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get bgShow;

  /// No description provided for @bgUnhideTip.
  ///
  /// In en, this message translates to:
  /// **'Show. The background shows this part again.'**
  String get bgUnhideTip;

  /// No description provided for @bgEarlier.
  ///
  /// In en, this message translates to:
  /// **'Move left'**
  String get bgEarlier;

  /// No description provided for @bgEarlierTip.
  ///
  /// In en, this message translates to:
  /// **'Move left. Puts this layer behind the one on its left.'**
  String get bgEarlierTip;

  /// No description provided for @bgEarlierFilterTip.
  ///
  /// In en, this message translates to:
  /// **'Move left. This filter then works before the one on its left.'**
  String get bgEarlierFilterTip;

  /// No description provided for @bgLater.
  ///
  /// In en, this message translates to:
  /// **'Move right'**
  String get bgLater;

  /// No description provided for @bgLaterTip.
  ///
  /// In en, this message translates to:
  /// **'Move right. Puts this layer in front of the one on its right.'**
  String get bgLaterTip;

  /// No description provided for @bgLaterFilterTip.
  ///
  /// In en, this message translates to:
  /// **'Move right. This filter then works after the one on its right.'**
  String get bgLaterFilterTip;

  /// No description provided for @bgCopy.
  ///
  /// In en, this message translates to:
  /// **'Duplicate'**
  String get bgCopy;

  /// No description provided for @bgCopyTip.
  ///
  /// In en, this message translates to:
  /// **'Duplicate. Adds a copy next to this part. Ctrl+Z removes it.'**
  String get bgCopyTip;

  /// No description provided for @bgShuffle.
  ///
  /// In en, this message translates to:
  /// **'Random settings'**
  String get bgShuffle;

  /// No description provided for @bgShuffleTip.
  ///
  /// In en, this message translates to:
  /// **'Random settings. Gives this part other settings at random. Ctrl+Z restores the old ones.'**
  String get bgShuffleTip;

  /// No description provided for @bgReset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get bgReset;

  /// No description provided for @bgResetTip.
  ///
  /// In en, this message translates to:
  /// **'Reset. Gives this part its first settings again. Ctrl+Z restores your settings.'**
  String get bgResetTip;

  /// No description provided for @bgRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get bgRemove;

  /// No description provided for @bgRemoveTip.
  ///
  /// In en, this message translates to:
  /// **'Remove. Takes this part out of the background. Ctrl+Z restores it.'**
  String get bgRemoveTip;

  /// No description provided for @bgStyle.
  ///
  /// In en, this message translates to:
  /// **'Style'**
  String get bgStyle;

  /// No description provided for @bgMood.
  ///
  /// In en, this message translates to:
  /// **'Mood'**
  String get bgMood;

  /// No description provided for @bgMoodsAll.
  ///
  /// In en, this message translates to:
  /// **'All {n} moods'**
  String bgMoodsAll(int n);

  /// No description provided for @bgMoodsAllTip.
  ///
  /// In en, this message translates to:
  /// **'All moods. Shows the moods for the other seasons too. The background does not change.'**
  String get bgMoodsAllTip;

  /// No description provided for @bgMoodsFewer.
  ///
  /// In en, this message translates to:
  /// **'Show fewer'**
  String get bgMoodsFewer;

  /// No description provided for @bgMoodsFewerTip.
  ///
  /// In en, this message translates to:
  /// **'Show fewer. Shows only the moods that go with this object. The background does not change.'**
  String get bgMoodsFewerTip;

  /// No description provided for @bgLighting.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get bgLighting;

  /// No description provided for @bgShape.
  ///
  /// In en, this message translates to:
  /// **'Shape'**
  String get bgShape;

  /// No description provided for @bgPlace.
  ///
  /// In en, this message translates to:
  /// **'Position'**
  String get bgPlace;

  /// No description provided for @bgMotion.
  ///
  /// In en, this message translates to:
  /// **'Motion'**
  String get bgMotion;

  /// No description provided for @bgLook.
  ///
  /// In en, this message translates to:
  /// **'Look'**
  String get bgLook;

  /// No description provided for @bgSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get bgSettings;

  /// No description provided for @bgPicture.
  ///
  /// In en, this message translates to:
  /// **'Picture'**
  String get bgPicture;

  /// No description provided for @bgPicturesHint.
  ///
  /// In en, this message translates to:
  /// **'These are the pictures in your media library.'**
  String get bgPicturesHint;

  /// No description provided for @bgPicturesNone.
  ///
  /// In en, this message translates to:
  /// **'Your media library has no pictures yet. Import one in Library, then return here.'**
  String get bgPicturesNone;

  /// No description provided for @bgLightFromTip.
  ///
  /// In en, this message translates to:
  /// **'Light direction. The light comes from the left, from above or from the right.'**
  String get bgLightFromTip;

  /// No description provided for @bgLightBehindTip.
  ///
  /// In en, this message translates to:
  /// **'Light from behind. A high value makes the object dark, with light around it.'**
  String get bgLightBehindTip;

  /// No description provided for @bgFollowTip.
  ///
  /// In en, this message translates to:
  /// **'Follow the colors. A low value keeps the colors of the object. A high value gives it the background colors.'**
  String get bgFollowTip;

  /// No description provided for @bgFromLeft.
  ///
  /// In en, this message translates to:
  /// **'Left'**
  String get bgFromLeft;

  /// No description provided for @bgFromAbove.
  ///
  /// In en, this message translates to:
  /// **'Above'**
  String get bgFromAbove;

  /// No description provided for @bgFromRight.
  ///
  /// In en, this message translates to:
  /// **'Right'**
  String get bgFromRight;

  /// No description provided for @bgSilhouette.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get bgSilhouette;

  /// No description provided for @bgArrange.
  ///
  /// In en, this message translates to:
  /// **'New arrangement'**
  String get bgArrange;

  /// No description provided for @bgArrangeTip.
  ///
  /// In en, this message translates to:
  /// **'New arrangement. Puts the parts of this pattern in other places. The other settings stay.'**
  String get bgArrangeTip;

  /// No description provided for @bgPlaceCentre.
  ///
  /// In en, this message translates to:
  /// **'Center'**
  String get bgPlaceCentre;

  /// No description provided for @bgPlaceLeft.
  ///
  /// In en, this message translates to:
  /// **'Left'**
  String get bgPlaceLeft;

  /// No description provided for @bgPlaceRight.
  ///
  /// In en, this message translates to:
  /// **'Right'**
  String get bgPlaceRight;

  /// No description provided for @bgPlaceLarge.
  ///
  /// In en, this message translates to:
  /// **'Large'**
  String get bgPlaceLarge;

  /// No description provided for @bgPlaceBelow.
  ///
  /// In en, this message translates to:
  /// **'From below'**
  String get bgPlaceBelow;

  /// No description provided for @bgPlaceAbove.
  ///
  /// In en, this message translates to:
  /// **'Small, high'**
  String get bgPlaceAbove;

  /// No description provided for @bgFlip.
  ///
  /// In en, this message translates to:
  /// **'Mirror left and right'**
  String get bgFlip;

  /// No description provided for @bgFlipTip.
  ///
  /// In en, this message translates to:
  /// **'Mirror left and right. Turns the object around. Select again to restore it.'**
  String get bgFlipTip;

  /// No description provided for @bgScale.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get bgScale;

  /// No description provided for @bgScaleTip.
  ///
  /// In en, this message translates to:
  /// **'Size. The mouse wheel on the preview also changes it.'**
  String get bgScaleTip;

  /// No description provided for @bgScalePattern.
  ///
  /// In en, this message translates to:
  /// **'Pattern size'**
  String get bgScalePattern;

  /// No description provided for @bgScalePatternTip.
  ///
  /// In en, this message translates to:
  /// **'Pattern size. Makes the whole pattern larger or smaller. The mouse wheel on the preview also changes it.'**
  String get bgScalePatternTip;

  /// No description provided for @bgTurn.
  ///
  /// In en, this message translates to:
  /// **'Rotate'**
  String get bgTurn;

  /// No description provided for @bgAcross.
  ///
  /// In en, this message translates to:
  /// **'Left, right'**
  String get bgAcross;

  /// No description provided for @bgUp.
  ///
  /// In en, this message translates to:
  /// **'Up, down'**
  String get bgUp;

  /// No description provided for @bgDragTip.
  ///
  /// In en, this message translates to:
  /// **'Position. You can also drag the preview.'**
  String get bgDragTip;

  /// No description provided for @bgLean.
  ///
  /// In en, this message translates to:
  /// **'Lean back'**
  String get bgLean;

  /// No description provided for @bgLeanTip.
  ///
  /// In en, this message translates to:
  /// **'Lean back. Puts the layer down like a floor.'**
  String get bgLeanTip;

  /// No description provided for @bgTilt.
  ///
  /// In en, this message translates to:
  /// **'Turn sideways'**
  String get bgTilt;

  /// No description provided for @bgTiltTip.
  ///
  /// In en, this message translates to:
  /// **'Turn sideways. Turns the layer like an open door.'**
  String get bgTiltTip;

  /// No description provided for @bgRepeat.
  ///
  /// In en, this message translates to:
  /// **'Number side by side'**
  String get bgRepeat;

  /// No description provided for @bgRepeatTip.
  ///
  /// In en, this message translates to:
  /// **'Number side by side. Shows the layer more than one time in a row.'**
  String get bgRepeatTip;

  /// No description provided for @bgArea.
  ///
  /// In en, this message translates to:
  /// **'Area'**
  String get bgArea;

  /// No description provided for @bgAreaTip.
  ///
  /// In en, this message translates to:
  /// **'Area. The layer shows only in this part of the screen.'**
  String get bgAreaTip;

  /// No description provided for @bgAreaAll.
  ///
  /// In en, this message translates to:
  /// **'Full screen'**
  String get bgAreaAll;

  /// No description provided for @bgAreaTop.
  ///
  /// In en, this message translates to:
  /// **'Top'**
  String get bgAreaTop;

  /// No description provided for @bgAreaBottom.
  ///
  /// In en, this message translates to:
  /// **'Bottom'**
  String get bgAreaBottom;

  /// No description provided for @bgAreaEdge.
  ///
  /// In en, this message translates to:
  /// **'Edges'**
  String get bgAreaEdge;

  /// No description provided for @bgAreaMiddle.
  ///
  /// In en, this message translates to:
  /// **'Center'**
  String get bgAreaMiddle;

  /// No description provided for @bgSpeed.
  ///
  /// In en, this message translates to:
  /// **'Speed'**
  String get bgSpeed;

  /// No description provided for @bgSpeedTip.
  ///
  /// In en, this message translates to:
  /// **'Speed. 0 stops the motion of this part.'**
  String get bgSpeedTip;

  /// No description provided for @bgWarp.
  ///
  /// In en, this message translates to:
  /// **'Liquid effect'**
  String get bgWarp;

  /// No description provided for @bgWarpTip.
  ///
  /// In en, this message translates to:
  /// **'Liquid effect. Bends the pattern like water.'**
  String get bgWarpTip;

  /// No description provided for @bgWarpSize.
  ///
  /// In en, this message translates to:
  /// **'Size of the waves'**
  String get bgWarpSize;

  /// No description provided for @bgWarpSizeTip.
  ///
  /// In en, this message translates to:
  /// **'Size of the waves. Sets how large the liquid effect is.'**
  String get bgWarpSizeTip;

  /// No description provided for @bgLight.
  ///
  /// In en, this message translates to:
  /// **'Brightness'**
  String get bgLight;

  /// No description provided for @bgContrast.
  ///
  /// In en, this message translates to:
  /// **'Contrast'**
  String get bgContrast;

  /// No description provided for @bgOpacity.
  ///
  /// In en, this message translates to:
  /// **'Opacity'**
  String get bgOpacity;

  /// No description provided for @bgOpacityTip.
  ///
  /// In en, this message translates to:
  /// **'Opacity. A low value lets the layers behind it show.'**
  String get bgOpacityTip;

  /// No description provided for @bgBlend.
  ///
  /// In en, this message translates to:
  /// **'Mix with layers behind'**
  String get bgBlend;

  /// No description provided for @bgBlendTip.
  ///
  /// In en, this message translates to:
  /// **'Mix with layers behind. Sets how this layer goes over the ones behind it. Ctrl+Z restores the old choice.'**
  String get bgBlendTip;

  /// No description provided for @bgBlendCover.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get bgBlendCover;

  /// No description provided for @bgBlendAdd.
  ///
  /// In en, this message translates to:
  /// **'Add light'**
  String get bgBlendAdd;

  /// No description provided for @bgBlendScreen.
  ///
  /// In en, this message translates to:
  /// **'Soft light'**
  String get bgBlendScreen;

  /// No description provided for @bgBlendDarken.
  ///
  /// In en, this message translates to:
  /// **'Darken'**
  String get bgBlendDarken;

  /// No description provided for @bgBlendDifference.
  ///
  /// In en, this message translates to:
  /// **'Color difference'**
  String get bgBlendDifference;

  /// No description provided for @bgBlendContrast.
  ///
  /// In en, this message translates to:
  /// **'More contrast'**
  String get bgBlendContrast;

  /// No description provided for @bgShownIn.
  ///
  /// In en, this message translates to:
  /// **'Shown in'**
  String get bgShownIn;

  /// No description provided for @bgShownInTip.
  ///
  /// In en, this message translates to:
  /// **'Shown in. The layer shows only in this part of the song. Ctrl+Z restores the old choice.'**
  String get bgShownInTip;

  /// No description provided for @bgWholeSong.
  ///
  /// In en, this message translates to:
  /// **'Full song'**
  String get bgWholeSong;

  /// No description provided for @bgSecond.
  ///
  /// In en, this message translates to:
  /// **'Second color'**
  String get bgSecond;

  /// No description provided for @bgSecondTip.
  ///
  /// In en, this message translates to:
  /// **'Second color. Sets how much of the second color shows between the main colors.'**
  String get bgSecondTip;

  /// No description provided for @bgOwn.
  ///
  /// In en, this message translates to:
  /// **'Own colors for this layer'**
  String get bgOwn;

  /// No description provided for @bgOwnTip.
  ///
  /// In en, this message translates to:
  /// **'Own colors for this layer. The layer then keeps its colors when the background colors change.'**
  String get bgOwnTip;

  /// No description provided for @bgToneGround.
  ///
  /// In en, this message translates to:
  /// **'Base'**
  String get bgToneGround;

  /// No description provided for @bgToneDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get bgToneDark;

  /// No description provided for @bgToneMain.
  ///
  /// In en, this message translates to:
  /// **'Main'**
  String get bgToneMain;

  /// No description provided for @bgToneLight.
  ///
  /// In en, this message translates to:
  /// **'Bright'**
  String get bgToneLight;

  /// No description provided for @bgToneSecond.
  ///
  /// In en, this message translates to:
  /// **'Second'**
  String get bgToneSecond;

  /// No description provided for @bgColoursOf.
  ///
  /// In en, this message translates to:
  /// **'Background colors'**
  String get bgColoursOf;

  /// No description provided for @bgPalette.
  ///
  /// In en, this message translates to:
  /// **'Palettes'**
  String get bgPalette;

  /// No description provided for @bgAdjust.
  ///
  /// In en, this message translates to:
  /// **'Your own colors'**
  String get bgAdjust;

  /// No description provided for @bgHue.
  ///
  /// In en, this message translates to:
  /// **'Shift colors'**
  String get bgHue;

  /// No description provided for @bgHueTip.
  ///
  /// In en, this message translates to:
  /// **'Shift colors. Changes all colors together.'**
  String get bgHueTip;

  /// No description provided for @bgWholeOf.
  ///
  /// In en, this message translates to:
  /// **'Whole background'**
  String get bgWholeOf;

  /// No description provided for @bgSaturation.
  ///
  /// In en, this message translates to:
  /// **'Color strength'**
  String get bgSaturation;

  /// No description provided for @bgSaturationTip.
  ///
  /// In en, this message translates to:
  /// **'Color strength. 0 makes the background black and white.'**
  String get bgSaturationTip;

  /// No description provided for @bgWarmth.
  ///
  /// In en, this message translates to:
  /// **'Warmth'**
  String get bgWarmth;

  /// No description provided for @bgWarmthTip.
  ///
  /// In en, this message translates to:
  /// **'Warmth. Left is more blue. Right is more yellow.'**
  String get bgWarmthTip;

  /// No description provided for @bgGlow.
  ///
  /// In en, this message translates to:
  /// **'Glow'**
  String get bgGlow;

  /// No description provided for @bgGlowTip.
  ///
  /// In en, this message translates to:
  /// **'Glow. Light goes out from the bright parts.'**
  String get bgGlowTip;

  /// No description provided for @bgGlowSize.
  ///
  /// In en, this message translates to:
  /// **'Size of the glow'**
  String get bgGlowSize;

  /// No description provided for @bgEdge.
  ///
  /// In en, this message translates to:
  /// **'Dark edges'**
  String get bgEdge;

  /// No description provided for @bgGrain.
  ///
  /// In en, this message translates to:
  /// **'Fine grain'**
  String get bgGrain;

  /// No description provided for @bgGrainTip.
  ///
  /// In en, this message translates to:
  /// **'Fine grain. Prevents bands in dark colors on an LED screen.'**
  String get bgGrainTip;

  /// No description provided for @bgSpeedAll.
  ///
  /// In en, this message translates to:
  /// **'Speed'**
  String get bgSpeedAll;

  /// No description provided for @bgSpeedAllTip.
  ///
  /// In en, this message translates to:
  /// **'Speed. Makes the whole background faster or slower.'**
  String get bgSpeedAllTip;

  /// No description provided for @bgSongParts.
  ///
  /// In en, this message translates to:
  /// **'Parts of the song'**
  String get bgSongParts;

  /// No description provided for @bgSongPartsHint.
  ///
  /// In en, this message translates to:
  /// **'The background can grow in a chorus and a bridge.'**
  String get bgSongPartsHint;

  /// No description provided for @bgRiseChorus.
  ///
  /// In en, this message translates to:
  /// **'More in chorus'**
  String get bgRiseChorus;

  /// No description provided for @bgRiseBridge.
  ///
  /// In en, this message translates to:
  /// **'More in bridge'**
  String get bgRiseBridge;

  /// No description provided for @bgRiseTip.
  ///
  /// In en, this message translates to:
  /// **'More. Sets how much light, glow and speed increase in this part of the song.'**
  String get bgRiseTip;

  /// No description provided for @bgChorusColour.
  ///
  /// In en, this message translates to:
  /// **'Colors in chorus'**
  String get bgChorusColour;

  /// No description provided for @bgChorusColourTip.
  ///
  /// In en, this message translates to:
  /// **'Colors in chorus. The background slowly changes to these colors in a chorus. Ctrl+Z restores the old choice.'**
  String get bgChorusColourTip;

  /// No description provided for @bgChorusSame.
  ///
  /// In en, this message translates to:
  /// **'Same as verse'**
  String get bgChorusSame;

  /// No description provided for @bgLyrics.
  ///
  /// In en, this message translates to:
  /// **'Lyrics'**
  String get bgLyrics;

  /// No description provided for @bgProtect.
  ///
  /// In en, this message translates to:
  /// **'Shade behind the lyrics'**
  String get bgProtect;

  /// No description provided for @bgProtectTip.
  ///
  /// In en, this message translates to:
  /// **'Shade behind the lyrics. Keeps white words easy to read on a bright pattern.'**
  String get bgProtectTip;

  /// No description provided for @bgSliderReset.
  ///
  /// In en, this message translates to:
  /// **'Double-click the line to set the first value again.'**
  String get bgSliderReset;

  /// No description provided for @bgMoveItself.
  ///
  /// In en, this message translates to:
  /// **'Moves by itself'**
  String get bgMoveItself;

  /// No description provided for @bgMoveOnTip.
  ///
  /// In en, this message translates to:
  /// **'Moves by itself. The value goes between two limits while the background runs.'**
  String get bgMoveOnTip;

  /// No description provided for @bgMoveOffTip.
  ///
  /// In en, this message translates to:
  /// **'Moves by itself. Select this to keep one value without motion.'**
  String get bgMoveOffTip;

  /// No description provided for @bgMoveSwing.
  ///
  /// In en, this message translates to:
  /// **'To and fro'**
  String get bgMoveSwing;

  /// No description provided for @bgMoveSwingTip.
  ///
  /// In en, this message translates to:
  /// **'To and fro. The value goes to the limit and returns.'**
  String get bgMoveSwingTip;

  /// No description provided for @bgMoveRound.
  ///
  /// In en, this message translates to:
  /// **'Full circle'**
  String get bgMoveRound;

  /// No description provided for @bgMoveRoundTip.
  ///
  /// In en, this message translates to:
  /// **'Full circle. The layer turns in one direction and does not stop.'**
  String get bgMoveRoundTip;

  /// No description provided for @bgMoveTo.
  ///
  /// In en, this message translates to:
  /// **'To'**
  String get bgMoveTo;

  /// No description provided for @bgMoveToTip.
  ///
  /// In en, this message translates to:
  /// **'To. The other limit of the motion.'**
  String get bgMoveToTip;

  /// No description provided for @bgMoveTurn.
  ///
  /// In en, this message translates to:
  /// **'One circle'**
  String get bgMoveTurn;

  /// No description provided for @bgMoveEvery.
  ///
  /// In en, this message translates to:
  /// **'One cycle'**
  String get bgMoveEvery;

  /// No description provided for @bgMoveEveryTip.
  ///
  /// In en, this message translates to:
  /// **'Time. Sets how long one full motion takes.'**
  String get bgMoveEveryTip;

  /// No description provided for @bgGone.
  ///
  /// In en, this message translates to:
  /// **'Deleted background'**
  String get bgGone;

  /// No description provided for @bgStateLiveSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved and on screen.'**
  String get bgStateLiveSaved;

  /// No description provided for @bgInUse.
  ///
  /// In en, this message translates to:
  /// **'In use now'**
  String get bgInUse;

  /// No description provided for @bgUsedHere.
  ///
  /// In en, this message translates to:
  /// **'uses this background'**
  String get bgUsedHere;

  /// No description provided for @bgLeaveSave.
  ///
  /// In en, this message translates to:
  /// **'Save and close'**
  String get bgLeaveSave;

  /// No description provided for @bgLeaveSaveTip.
  ///
  /// In en, this message translates to:
  /// **'Save and close. Keeps this background in your library. Then the maker closes.'**
  String get bgLeaveSaveTip;

  /// No description provided for @bgRestored.
  ///
  /// In en, this message translates to:
  /// **'Restored: {name}'**
  String bgRestored(String name);

  /// No description provided for @bgDeleteLive.
  ///
  /// In en, this message translates to:
  /// **'This background is on a screen now. Show a different one, then delete it.'**
  String get bgDeleteLive;

  /// No description provided for @bgGoneNotice.
  ///
  /// In en, this message translates to:
  /// **'This background is no longer in the library. The song uses the automatic one.'**
  String get bgGoneNotice;

  /// No description provided for @bgUseInSong.
  ///
  /// In en, this message translates to:
  /// **'Use in a song'**
  String get bgUseInSong;

  /// No description provided for @bgUseInSongTip.
  ///
  /// In en, this message translates to:
  /// **'Use in a song. Choose a song in the open rundown. It then uses this background. Ctrl+Z restores the previous one.'**
  String get bgUseInSongTip;

  /// No description provided for @bgFindSong.
  ///
  /// In en, this message translates to:
  /// **'Find a song'**
  String get bgFindSong;

  /// No description provided for @bgUsedIn.
  ///
  /// In en, this message translates to:
  /// **'Used in: {name}'**
  String bgUsedIn(String name);

  /// No description provided for @bgTurnBlock.
  ///
  /// In en, this message translates to:
  /// **'Rotation and repetition'**
  String get bgTurnBlock;

  /// No description provided for @bgMaker.
  ///
  /// In en, this message translates to:
  /// **'Background maker'**
  String get bgMaker;

  /// No description provided for @bgAutoTip.
  ///
  /// In en, this message translates to:
  /// **'Automatic. The background follows the words of the song. Select another background to replace it.'**
  String get bgAutoTip;

  /// No description provided for @bgFollowCardTip.
  ///
  /// In en, this message translates to:
  /// **'Follow song card. This slide uses the background of the card. Select another background to replace it.'**
  String get bgFollowCardTip;

  /// No description provided for @bgContentTip.
  ///
  /// In en, this message translates to:
  /// **'Follow the content. Uses the background of the card or the slide. Select another background to replace it.'**
  String get bgContentTip;

  /// No description provided for @bgOffTip.
  ///
  /// In en, this message translates to:
  /// **'No background. The words stay on an empty screen. Select another background to bring one back.'**
  String get bgOffTip;

  /// No description provided for @bgSolidTip.
  ///
  /// In en, this message translates to:
  /// **'Color. Fills the screen with one color, which you set below this field. Select another background to replace it.'**
  String get bgSolidTip;

  /// No description provided for @bgNoDefaultTip.
  ///
  /// In en, this message translates to:
  /// **'None. The screen stays black while no background is on air. Select a background to fill it.'**
  String get bgNoDefaultTip;

  /// No description provided for @bgPickCard.
  ///
  /// In en, this message translates to:
  /// **'Click a background to use it on this card. The other songs do not change.'**
  String get bgPickCard;

  /// No description provided for @bgStartOther.
  ///
  /// In en, this message translates to:
  /// **'Start from another background'**
  String get bgStartOther;

  /// No description provided for @bgStartOtherTip.
  ///
  /// In en, this message translates to:
  /// **'Start from another background. Opens the ready backgrounds below. Your work stays until you choose one.'**
  String get bgStartOtherTip;

  /// No description provided for @bgStartShut.
  ///
  /// In en, this message translates to:
  /// **'Close the list'**
  String get bgStartShut;

  /// No description provided for @bgStartShutTip.
  ///
  /// In en, this message translates to:
  /// **'Close the list. Gives the preview more room. Your work stays.'**
  String get bgStartShutTip;

  /// No description provided for @bgLayerMore.
  ///
  /// In en, this message translates to:
  /// **'More actions for this layer. Opens a menu to move, copy or reset it.'**
  String get bgLayerMore;

  /// No description provided for @bgFilterMore.
  ///
  /// In en, this message translates to:
  /// **'More actions for this filter. Opens a menu to move, copy or reset it.'**
  String get bgFilterMore;

  /// No description provided for @bgSeconds.
  ///
  /// In en, this message translates to:
  /// **'{n} s'**
  String bgSeconds(int n);

  /// No description provided for @bgStateOnAir.
  ///
  /// In en, this message translates to:
  /// **'On screen now'**
  String get bgStateOnAir;

  /// No description provided for @bgStateLive.
  ///
  /// In en, this message translates to:
  /// **'Not saved. Saving changes the screen at once.'**
  String get bgStateLive;

  /// No description provided for @bgLeaveBodyLive.
  ///
  /// In en, this message translates to:
  /// **'This background is on screen now. Saving changes the screen at once. Discarding loses your changes.'**
  String get bgLeaveBodyLive;

  /// No description provided for @bgFor.
  ///
  /// In en, this message translates to:
  /// **'Background · {name}'**
  String bgFor(String name);

  /// No description provided for @bgFindClear.
  ///
  /// In en, this message translates to:
  /// **'Clear the search'**
  String get bgFindClear;

  /// No description provided for @bgFindClearTip.
  ///
  /// In en, this message translates to:
  /// **'Clear the search. Shows everything again.'**
  String get bgFindClearTip;

  /// No description provided for @bgCategoryTip.
  ///
  /// In en, this message translates to:
  /// **'Category. Shows only one group. The background does not change.'**
  String get bgCategoryTip;

  /// No description provided for @bgDeleteUsedTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete “{name}”?'**
  String bgDeleteUsedTitle(String name);

  /// No description provided for @bgDeleteUsedBody.
  ///
  /// In en, this message translates to:
  /// **'Used in: {names}. After this, the automatic background shows there. Ctrl+Z brings yours back.'**
  String bgDeleteUsedBody(String names);

  /// No description provided for @bgNone.
  ///
  /// In en, this message translates to:
  /// **'Nothing matches. Try a shorter word.'**
  String get bgNone;

  /// No description provided for @bgBack.
  ///
  /// In en, this message translates to:
  /// **'Back to backgrounds'**
  String get bgBack;

  /// No description provided for @bgFindName.
  ///
  /// In en, this message translates to:
  /// **'Find a background'**
  String get bgFindName;

  /// No description provided for @bgMoodWhole.
  ///
  /// In en, this message translates to:
  /// **'Mood of the whole background'**
  String get bgMoodWhole;

  /// No description provided for @bgPickLive.
  ///
  /// In en, this message translates to:
  /// **'Click a background to use it on this card. This card is on screen now: the new background shows from the next slide.'**
  String get bgPickLive;

  /// No description provided for @bgSongChanged.
  ///
  /// In en, this message translates to:
  /// **'Background changed: {name}'**
  String bgSongChanged(String name);

  /// No description provided for @bgSymbol.
  ///
  /// In en, this message translates to:
  /// **'Symbol'**
  String get bgSymbol;

  /// No description provided for @bgHard.
  ///
  /// In en, this message translates to:
  /// **'Lyrics are hard to read'**
  String get bgHard;

  /// No description provided for @bgClear.
  ///
  /// In en, this message translates to:
  /// **'Make lyrics clear'**
  String get bgClear;

  /// No description provided for @bgClearTip.
  ///
  /// In en, this message translates to:
  /// **'Make lyrics clear. Darkens the background behind the lyrics just enough. Ctrl+Z reverses this.'**
  String get bgClearTip;

  /// No description provided for @bgShadeTip.
  ///
  /// In en, this message translates to:
  /// **'Shade behind the lyrics. A small value shows more of the picture. A large value makes the lyrics easier to read.'**
  String get bgShadeTip;

  /// No description provided for @setLicense.
  ///
  /// In en, this message translates to:
  /// **'Free software under the GNU GPL-3.0 licence.'**
  String get setLicense;

  /// No description provided for @setSourceCode.
  ///
  /// In en, this message translates to:
  /// **'Open the source code on GitHub in the browser'**
  String get setSourceCode;

  /// No description provided for @songImport.
  ///
  /// In en, this message translates to:
  /// **'Import songs'**
  String get songImport;

  /// No description provided for @songImportTip.
  ///
  /// In en, this message translates to:
  /// **'Import songs. Opens a window to add songs from other programs. Nothing changes until you choose a source.'**
  String get songImportTip;

  /// No description provided for @songImportHint.
  ///
  /// In en, this message translates to:
  /// **'Adds the songs of your other program to this library. Songs that you already have are skipped.'**
  String get songImportHint;

  /// No description provided for @songImportLooking.
  ///
  /// In en, this message translates to:
  /// **'Looking for songs on this computer…'**
  String get songImportLooking;

  /// No description provided for @songImportHere.
  ///
  /// In en, this message translates to:
  /// **'Found on this computer'**
  String get songImportHere;

  /// No description provided for @songImportFrom.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{Import 1 song from {name}} other{Import {n} songs from {name}}}'**
  String songImportFrom(String name, num n);

  /// No description provided for @songImportFromTip.
  ///
  /// In en, this message translates to:
  /// **'Import from {name}. Adds its songs to the library. The booth saves a backup first, and the screens do not change.'**
  String songImportFromTip(String name);

  /// No description provided for @songImportElsewhere.
  ///
  /// In en, this message translates to:
  /// **'From another place'**
  String get songImportElsewhere;

  /// No description provided for @importFiles.
  ///
  /// In en, this message translates to:
  /// **'Choose files'**
  String get importFiles;

  /// No description provided for @importFolder.
  ///
  /// In en, this message translates to:
  /// **'Choose folder'**
  String get importFolder;

  /// No description provided for @songImportFilesTip.
  ///
  /// In en, this message translates to:
  /// **'Choose files. Opens the file window of this computer, then adds the songs in your files. The booth saves a backup first, and the screens do not change.'**
  String get songImportFilesTip;

  /// No description provided for @songImportFolderTip.
  ///
  /// In en, this message translates to:
  /// **'Choose folder. Opens the folder window of this computer, then adds all songs in that folder. The booth saves a backup first, and the screens do not change.'**
  String get songImportFolderTip;

  /// No description provided for @songImporting.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =0{Reading the songs…} =1{1 song added so far…} other{{n} songs added so far…}}'**
  String songImporting(int n);

  /// No description provided for @songImportCanClose.
  ///
  /// In en, this message translates to:
  /// **'You can close this window. The import continues, and the screens do not change.'**
  String get songImportCanClose;

  /// No description provided for @songImportDone.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 song added to the library} other{{n} songs added to the library}}'**
  String songImportDone(int n);

  /// No description provided for @songImportNothing.
  ///
  /// In en, this message translates to:
  /// **'No songs found'**
  String get songImportNothing;

  /// No description provided for @songImportNothingHint.
  ///
  /// In en, this message translates to:
  /// **'Choose the file or folder where the other program keeps its songs.'**
  String get songImportNothingHint;

  /// No description provided for @songImportAll.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{You already have this song} other{You already have all {n} songs}}'**
  String songImportAll(int n);

  /// No description provided for @songImportAlready.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 song was already in the library.} other{{n} songs were already in the library.}}'**
  String songImportAlready(int n);

  /// No description provided for @songImportUnread.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 file could not be read:} other{{n} files could not be read:}}'**
  String songImportUnread(int n);

  /// No description provided for @songImportBackup.
  ///
  /// In en, this message translates to:
  /// **'The library from before the import is a backup in Settings > Import and backups.'**
  String get songImportBackup;

  /// No description provided for @songImportMore.
  ///
  /// In en, this message translates to:
  /// **'Import more songs'**
  String get songImportMore;

  /// No description provided for @songImportMoreTip.
  ///
  /// In en, this message translates to:
  /// **'Import more songs. Shows the sources again. The songs you added stay in the library.'**
  String get songImportMoreTip;

  /// No description provided for @songImportStopped.
  ///
  /// In en, this message translates to:
  /// **'The import stopped. The songs added so far stay in the library. Import again to add the rest.'**
  String get songImportStopped;

  /// No description provided for @setProPresenterReplaces.
  ///
  /// In en, this message translates to:
  /// **'Replaces your whole library.'**
  String get setProPresenterReplaces;

  /// No description provided for @bibles.
  ///
  /// In en, this message translates to:
  /// **'Bible translations'**
  String get bibles;

  /// No description provided for @biblesBuiltIn.
  ///
  /// In en, this message translates to:
  /// **'Included with the app: {names}'**
  String biblesBuiltIn(String names);

  /// No description provided for @biblesNone.
  ///
  /// In en, this message translates to:
  /// **'No translation yet. Add one to show Bible verses.'**
  String get biblesNone;

  /// No description provided for @bibleAdd.
  ///
  /// In en, this message translates to:
  /// **'Add translation'**
  String get bibleAdd;

  /// No description provided for @bibleAddTip.
  ///
  /// In en, this message translates to:
  /// **'Add translation. Opens a window to add a Bible from a file. Nothing changes until you save.'**
  String get bibleAddTip;

  /// No description provided for @bibleAddHint.
  ///
  /// In en, this message translates to:
  /// **'Choose the file of a Bible that your church may use.'**
  String get bibleAddHint;

  /// No description provided for @bibleFile.
  ///
  /// In en, this message translates to:
  /// **'Choose file'**
  String get bibleFile;

  /// No description provided for @bibleFileTip.
  ///
  /// In en, this message translates to:
  /// **'Choose file. Opens the file window of this computer, then shows what the file contains. Nothing changes until you save.'**
  String get bibleFileTip;

  /// No description provided for @bibleFolderTip.
  ///
  /// In en, this message translates to:
  /// **'Choose folder. Opens the folder window of this computer, then shows which books the folder contains. Nothing changes until you save.'**
  String get bibleFolderTip;

  /// No description provided for @bibleReading.
  ///
  /// In en, this message translates to:
  /// **'Reading the Bible…'**
  String get bibleReading;

  /// No description provided for @bibleSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving the Bible…'**
  String get bibleSaving;

  /// No description provided for @bibleName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get bibleName;

  /// No description provided for @bibleShort.
  ///
  /// In en, this message translates to:
  /// **'Short name'**
  String get bibleShort;

  /// No description provided for @bibleShortHint.
  ///
  /// In en, this message translates to:
  /// **'Up to 12 letters and numbers, for example TB2. It can show after the reference on the screens.'**
  String get bibleShortHint;

  /// No description provided for @bibleLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get bibleLanguage;

  /// No description provided for @bibleOtherLanguage.
  ///
  /// In en, this message translates to:
  /// **'Other language'**
  String get bibleOtherLanguage;

  /// No description provided for @bibleCopyright.
  ///
  /// In en, this message translates to:
  /// **'Copyright'**
  String get bibleCopyright;

  /// No description provided for @bibleBooks.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 book} other{{n} books}}'**
  String bibleBooks(int n);

  /// No description provided for @bibleSaveTip.
  ///
  /// In en, this message translates to:
  /// **'Add translation. Saves this Bible on the booth computer for your verses. The screens do not change.'**
  String get bibleSaveTip;

  /// No description provided for @bibleReplaces.
  ///
  /// In en, this message translates to:
  /// **'{name} is already in your list. If you save, this file replaces it.'**
  String bibleReplaces(String name);

  /// No description provided for @bibleExists.
  ///
  /// In en, this message translates to:
  /// **'{name} is taken. Choose another short name of up to 12 letters and numbers, for example TB2.'**
  String bibleExists(String name);

  /// No description provided for @bibleUnreadable.
  ///
  /// In en, this message translates to:
  /// **'myPresenter cannot read a Bible from this. Choose an OSIS, Zefania, OpenSong, USFM or JSON file.'**
  String get bibleUnreadable;

  /// No description provided for @bibleNotSaved.
  ///
  /// In en, this message translates to:
  /// **'The Bible is not saved. Try again.'**
  String get bibleNotSaved;

  /// No description provided for @bibleRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove translation'**
  String get bibleRemove;

  /// No description provided for @bibleRemoveTip.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}. Asks first, then deletes this translation from the booth computer. Verses in your rundowns stay.'**
  String bibleRemoveTip(String name);

  /// No description provided for @bibleRemoveTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}?'**
  String bibleRemoveTitle(String name);

  /// No description provided for @bibleRemoveBody.
  ///
  /// In en, this message translates to:
  /// **'Verses that are already in your rundowns stay. To use this translation again, add its file again.'**
  String get bibleRemoveBody;

  /// No description provided for @frLibSongs.
  ///
  /// In en, this message translates to:
  /// **'Import songs from another program'**
  String get frLibSongs;

  /// No description provided for @frLibSongsBody.
  ///
  /// In en, this message translates to:
  /// **'From OpenLP, EasyWorship, FreeShow, OpenSong, OpenLyrics or ChordPro. You import them in the last step.'**
  String get frLibSongsBody;

  /// No description provided for @frLibSongsFound.
  ///
  /// In en, this message translates to:
  /// **'Found on this computer: {names}. You import them in the last step.'**
  String frLibSongsFound(String names);

  /// No description provided for @setMove.
  ///
  /// In en, this message translates to:
  /// **'Move from another program'**
  String get setMove;

  /// No description provided for @findSongImport.
  ///
  /// In en, this message translates to:
  /// **'import songs openlp easyworship freeshow opensong openlyrics chordpro propresenter pro6 migrate other program'**
  String get findSongImport;

  /// No description provided for @findBibleImport.
  ///
  /// In en, this message translates to:
  /// **'import bible translation version osis zefania usfm verse'**
  String get findBibleImport;

  /// No description provided for @songImportCount.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 song} other{{n} songs}}'**
  String songImportCount(int n);

  /// No description provided for @songImportTitles.
  ///
  /// In en, this message translates to:
  /// **'{titles} and more'**
  String songImportTitles(String titles);

  /// No description provided for @songImportWhat.
  ///
  /// In en, this message translates to:
  /// **'Where other programs keep their songs'**
  String get songImportWhat;

  /// No description provided for @songImportWhatOpenLP.
  ///
  /// In en, this message translates to:
  /// **'The file songs.sqlite in %APPDATA%\\openlp\\data\\songs'**
  String get songImportWhatOpenLP;

  /// No description provided for @songImportWhatEasyWorship.
  ///
  /// In en, this message translates to:
  /// **'The folder Public Documents\\Softouch\\EasyWorship'**
  String get songImportWhatEasyWorship;

  /// No description provided for @songImportWhatFreeShow.
  ///
  /// In en, this message translates to:
  /// **'The folder Documents\\FreeShow\\Shows'**
  String get songImportWhatFreeShow;

  /// No description provided for @songImportWhatOpenSong.
  ///
  /// In en, this message translates to:
  /// **'The folder Documents\\OpenSong\\Songs'**
  String get songImportWhatOpenSong;

  /// No description provided for @songImportWhatProPresenter6.
  ///
  /// In en, this message translates to:
  /// **'The folder Documents\\ProPresenter6'**
  String get songImportWhatProPresenter6;

  /// No description provided for @songImportWhatProPresenter7.
  ///
  /// In en, this message translates to:
  /// **'The .pro files in Documents\\ProPresenter\\Libraries'**
  String get songImportWhatProPresenter7;

  /// No description provided for @songImportWhatFiles.
  ///
  /// In en, this message translates to:
  /// **'The song files, or the folder with all of them'**
  String get songImportWhatFiles;

  /// No description provided for @songImportOf.
  ///
  /// In en, this message translates to:
  /// **'{n} of {all} songs'**
  String songImportOf(int n, int all);

  /// No description provided for @songImportUnreadHelp.
  ///
  /// In en, this message translates to:
  /// **'These files are damaged or contain no lyrics. Export the songs again from your other program, or paste the lyrics with Create song.'**
  String get songImportUnreadHelp;

  /// No description provided for @setMoveSongs.
  ///
  /// In en, this message translates to:
  /// **'Songs from another program'**
  String get setMoveSongs;

  /// No description provided for @setMoveSongsHint.
  ///
  /// In en, this message translates to:
  /// **'Adds songs from OpenLP, EasyWorship, FreeShow, OpenSong, OpenLyrics and ChordPro. Your library stays.'**
  String get setMoveSongsHint;

  /// No description provided for @bibleFormats.
  ///
  /// In en, this message translates to:
  /// **'Files that end in .xml, .usfm, .sfm or .json work: OSIS, Zefania, OpenSong and USFM. If each book has its own file, choose the folder.'**
  String get bibleFormats;

  /// No description provided for @bibleSomeBooks.
  ///
  /// In en, this message translates to:
  /// **'Only {n} of 66 books'**
  String bibleSomeBooks(int n);

  /// No description provided for @bibleOther.
  ///
  /// In en, this message translates to:
  /// **'Choose another file'**
  String get bibleOther;

  /// No description provided for @bibleOtherTip.
  ///
  /// In en, this message translates to:
  /// **'Choose another file. Returns to the first step, where you choose the file. Nothing is saved.'**
  String get bibleOtherTip;

  /// No description provided for @bibleNotRemoved.
  ///
  /// In en, this message translates to:
  /// **'The translation is still there. Try again.'**
  String get bibleNotRemoved;

  /// No description provided for @songImportDoneUnread.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =0{No songs added} =1{1 song added} other{{n} songs added}}, {files, plural, =1{1 file could not be read} other{{files} files could not be read}}. Open Import songs again to see which.'**
  String songImportDoneUnread(int n, int files);

  /// No description provided for @songImportNoneNew.
  ///
  /// In en, this message translates to:
  /// **'{name}: all its songs are already in the library.'**
  String songImportNoneNew(String name);

  /// No description provided for @setControllers.
  ///
  /// In en, this message translates to:
  /// **'MIDI and OSC'**
  String get setControllers;

  /// No description provided for @findControllers.
  ///
  /// In en, this message translates to:
  /// **'pedal foot switch pad keyboard controller remote program change note Ableton QLab TouchOSC'**
  String get findControllers;

  /// No description provided for @ctlMidi.
  ///
  /// In en, this message translates to:
  /// **'MIDI'**
  String get ctlMidi;

  /// No description provided for @ctlLead.
  ///
  /// In en, this message translates to:
  /// **'A MIDI pedal, pad or keyboard can change the slides. Connect it to this computer, then select it here.'**
  String get ctlLead;

  /// No description provided for @ctlLooking.
  ///
  /// In en, this message translates to:
  /// **'Looking for MIDI devices'**
  String get ctlLooking;

  /// No description provided for @ctlDevice.
  ///
  /// In en, this message translates to:
  /// **'MIDI device'**
  String get ctlDevice;

  /// No description provided for @ctlDeviceTip.
  ///
  /// In en, this message translates to:
  /// **'MIDI device. Selects the device that changes the slides. Select “None” to use no device. This choice does not change the screens.'**
  String get ctlDeviceTip;

  /// No description provided for @ctlNoMidi.
  ///
  /// In en, this message translates to:
  /// **'MIDI works on a booth computer with Windows or macOS.'**
  String get ctlNoMidi;

  /// No description provided for @ctlNoDevice.
  ///
  /// In en, this message translates to:
  /// **'No MIDI device found. When you connect one, it appears here by itself.'**
  String get ctlNoDevice;

  /// No description provided for @ctlLost.
  ///
  /// In en, this message translates to:
  /// **'This device is not connected. Check the cable. Its keys work again when you connect it.'**
  String get ctlLost;

  /// No description provided for @ctlPress.
  ///
  /// In en, this message translates to:
  /// **'Press a key on the MIDI device. It appears here.'**
  String get ctlPress;

  /// No description provided for @ctlHeld.
  ///
  /// In en, this message translates to:
  /// **'While this page is open, the MIDI device and OSC messages do not change the screens. Keyboard shortcuts still do.'**
  String get ctlHeld;

  /// No description provided for @ctlNote.
  ///
  /// In en, this message translates to:
  /// **'Note {n}'**
  String ctlNote(String n);

  /// No description provided for @ctlProgram.
  ///
  /// In en, this message translates to:
  /// **'Program change {n}'**
  String ctlProgram(String n);

  /// No description provided for @ctlControl.
  ///
  /// In en, this message translates to:
  /// **'Control {n}'**
  String ctlControl(String n);

  /// No description provided for @ctlChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose what it does'**
  String get ctlChoose;

  /// No description provided for @ctlAction.
  ///
  /// In en, this message translates to:
  /// **'What this key does'**
  String get ctlAction;

  /// No description provided for @ctlActionTip.
  ///
  /// In en, this message translates to:
  /// **'What this key does. Selects the action of this key. It works after you close this page. This choice does not change the screens.'**
  String get ctlActionTip;

  /// No description provided for @ctlRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove this action'**
  String get ctlRemove;

  /// No description provided for @ctlRemoveTip.
  ///
  /// In en, this message translates to:
  /// **'Remove this action. The key on the device then does nothing. Press it again to select a new action.'**
  String get ctlRemoveTip;

  /// No description provided for @ctlNextCard.
  ///
  /// In en, this message translates to:
  /// **'Next card'**
  String get ctlNextCard;

  /// No description provided for @ctlPreviousCard.
  ///
  /// In en, this message translates to:
  /// **'Previous card'**
  String get ctlPreviousCard;

  /// No description provided for @ctlSlides.
  ///
  /// In en, this message translates to:
  /// **'One key for each slide, from slide 1'**
  String get ctlSlides;

  /// No description provided for @ctlSection.
  ///
  /// In en, this message translates to:
  /// **'Next {name}'**
  String ctlSection(String name);

  /// No description provided for @ctlOsc.
  ///
  /// In en, this message translates to:
  /// **'OSC'**
  String get ctlOsc;

  /// No description provided for @ctlOscLead.
  ///
  /// In en, this message translates to:
  /// **'Other programs and tablets on the network can change the slides with OSC messages, for example QLab or TouchOSC. When this is on, every device on this network can change the screens.'**
  String get ctlOscLead;

  /// No description provided for @ctlOscOn.
  ///
  /// In en, this message translates to:
  /// **'Receive OSC messages'**
  String get ctlOscOn;

  /// No description provided for @ctlOscPort.
  ///
  /// In en, this message translates to:
  /// **'UDP port'**
  String get ctlOscPort;

  /// No description provided for @ctlOscTaken.
  ///
  /// In en, this message translates to:
  /// **'Another program on this computer uses this port. Choose another port here and in the program that sends.'**
  String get ctlOscTaken;

  /// No description provided for @ctlSustain.
  ///
  /// In en, this message translates to:
  /// **'Sustain pedal (control 64)'**
  String get ctlSustain;

  /// No description provided for @ctlChorus.
  ///
  /// In en, this message translates to:
  /// **'Chorus'**
  String get ctlChorus;

  /// No description provided for @ctlSlide.
  ///
  /// In en, this message translates to:
  /// **'Slide {n}'**
  String ctlSlide(String n);

  /// No description provided for @ctlOscNone.
  ///
  /// In en, this message translates to:
  /// **'None yet'**
  String get ctlOscNone;

  /// No description provided for @ctlOscLast.
  ///
  /// In en, this message translates to:
  /// **'Last message'**
  String get ctlOscLast;

  /// No description provided for @ctlOscUnknown.
  ///
  /// In en, this message translates to:
  /// **'myPresenter does not know the last message: {text}'**
  String ctlOscUnknown(String text);

  /// No description provided for @ctlOscGuide.
  ///
  /// In en, this message translates to:
  /// **'All OSC messages'**
  String get ctlOscGuide;

  /// No description provided for @ctlPick.
  ///
  /// In en, this message translates to:
  /// **'Choose your device'**
  String get ctlPick;

  /// No description provided for @ctlNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes {a} to {b}'**
  String ctlNotes(String a, String b);

  /// No description provided for @ctlPrograms.
  ///
  /// In en, this message translates to:
  /// **'Program change {a} to {b}'**
  String ctlPrograms(String a, String b);

  /// No description provided for @ctlOscAddress.
  ///
  /// In en, this message translates to:
  /// **'Address of this computer'**
  String get ctlOscAddress;

  /// No description provided for @ctlOscNoNetwork.
  ///
  /// In en, this message translates to:
  /// **'This computer is not on a network.'**
  String get ctlOscNoNetwork;

  /// No description provided for @setMore.
  ///
  /// In en, this message translates to:
  /// **'More connections'**
  String get setMore;

  /// No description provided for @setCameras.
  ///
  /// In en, this message translates to:
  /// **'Cameras'**
  String get setCameras;

  /// No description provided for @findCameras.
  ///
  /// In en, this message translates to:
  /// **'camera video capture HDMI USB NDI webcam'**
  String get findCameras;

  /// No description provided for @camLead.
  ///
  /// In en, this message translates to:
  /// **'Add a camera here. Then select a song card in Edit, select Background, and choose the camera in the group Cameras.'**
  String get camLead;

  /// No description provided for @camAddTitle.
  ///
  /// In en, this message translates to:
  /// **'Add a camera'**
  String get camAddTitle;

  /// No description provided for @camAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get camAdd;

  /// No description provided for @camAddTip.
  ///
  /// In en, this message translates to:
  /// **'Add. Puts this camera in the background library. The screens do not change.'**
  String get camAddTip;

  /// No description provided for @camOnNetwork.
  ///
  /// In en, this message translates to:
  /// **'On the network (NDI)'**
  String get camOnNetwork;

  /// No description provided for @camOnComputer.
  ///
  /// In en, this message translates to:
  /// **'Connected to this computer'**
  String get camOnComputer;

  /// No description provided for @camLooking.
  ///
  /// In en, this message translates to:
  /// **'Looking for cameras'**
  String get camLooking;

  /// No description provided for @camNone.
  ///
  /// In en, this message translates to:
  /// **'No camera found. Connect a camera or a capture device to this computer, or start an NDI source on the network. It appears here by itself.'**
  String get camNone;

  /// No description provided for @camNoneHere.
  ///
  /// In en, this message translates to:
  /// **'No camera found. Connect a camera or a capture device to this computer. It appears here by itself.'**
  String get camNoneHere;

  /// No description provided for @camNoMore.
  ///
  /// In en, this message translates to:
  /// **'No other camera found. When you connect one, it appears here by itself.'**
  String get camNoMore;

  /// No description provided for @camNoNdi.
  ///
  /// In en, this message translates to:
  /// **'To use cameras on the network, install NDI Tools on this computer. Then close myPresenter and open it again.'**
  String get camNoNdi;

  /// No description provided for @camNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get camNameLabel;

  /// No description provided for @camName.
  ///
  /// In en, this message translates to:
  /// **'Name of the camera'**
  String get camName;

  /// No description provided for @camNameNeeded.
  ///
  /// In en, this message translates to:
  /// **'Type a name of up to 80 characters.'**
  String get camNameNeeded;

  /// No description provided for @camSource.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get camSource;

  /// No description provided for @camSourceTip.
  ///
  /// In en, this message translates to:
  /// **'Source. Chooses the camera or the NDI source for this name. The screens that show it change immediately.'**
  String get camSourceTip;

  /// No description provided for @camRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove camera'**
  String get camRemove;

  /// No description provided for @camRemoveTip.
  ///
  /// In en, this message translates to:
  /// **'Remove camera. Removes it from the background library. Songs that use it show their automatic background. Add the same camera again to restore it.'**
  String get camRemoveTip;

  /// No description provided for @camRemoveLiveTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove the camera {name}?'**
  String camRemoveLiveTitle(String name);

  /// No description provided for @camRemoveLiveBody.
  ///
  /// In en, this message translates to:
  /// **'This camera is behind the lyrics now. The lyrics stay. Songs with this camera show their automatic background. If you add the same camera again, these songs show it again.'**
  String get camRemoveLiveBody;

  /// No description provided for @camWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the picture'**
  String get camWaiting;

  /// No description provided for @camNoPicture.
  ///
  /// In en, this message translates to:
  /// **'No picture'**
  String get camNoPicture;

  /// No description provided for @camShows.
  ///
  /// In en, this message translates to:
  /// **'Picture received · {size} · {rate} frames per second'**
  String camShows(String size, String rate);

  /// No description provided for @camCheckSource.
  ///
  /// In en, this message translates to:
  /// **'No picture. Make sure that the NDI source runs on the network.'**
  String get camCheckSource;

  /// No description provided for @camCheckCable.
  ///
  /// In en, this message translates to:
  /// **'No picture. Check the cable, and close other programs that use this camera.'**
  String get camCheckCable;

  /// No description provided for @camGone.
  ///
  /// In en, this message translates to:
  /// **'Removed camera'**
  String get camGone;

  /// No description provided for @camGoneNotice.
  ///
  /// In en, this message translates to:
  /// **'This camera is no longer in Settings. The song uses the automatic background.'**
  String get camGoneNotice;

  /// No description provided for @camMissingTip.
  ///
  /// In en, this message translates to:
  /// **'No picture. The song shows its automatic background. Opens the page Cameras of Settings. The screens do not change.'**
  String get camMissingTip;

  /// No description provided for @camManage.
  ///
  /// In en, this message translates to:
  /// **'Manage cameras'**
  String get camManage;

  /// No description provided for @camManageTip.
  ///
  /// In en, this message translates to:
  /// **'Manage cameras. Closes this window and opens the page Cameras of Settings. The screens do not change.'**
  String get camManageTip;

  /// No description provided for @camNamed.
  ///
  /// In en, this message translates to:
  /// **'Camera · {name}'**
  String camNamed(String name);

  /// No description provided for @camFindSilent.
  ///
  /// In en, this message translates to:
  /// **'Camera without a picture · {name}. The song shows its automatic background.'**
  String camFindSilent(String name);

  /// No description provided for @camFindGone.
  ///
  /// In en, this message translates to:
  /// **'The camera of this background is not in Settings. The song shows its automatic background.'**
  String get camFindGone;

  /// No description provided for @healthCamera.
  ///
  /// In en, this message translates to:
  /// **'No picture from {name}'**
  String healthCamera(String name);

  /// No description provided for @healthCameraEffect.
  ///
  /// In en, this message translates to:
  /// **'The screens keep the last picture of the camera, or show the automatic background of the song.'**
  String get healthCameraEffect;

  /// No description provided for @healthCameraSteps.
  ///
  /// In en, this message translates to:
  /// **'Make sure that the camera is on.\nCheck its cable or its network.\nOpen Settings, Cameras to see the picture.'**
  String get healthCameraSteps;
}

class _SDelegate extends LocalizationsDelegate<S> {
  const _SDelegate();

  @override
  Future<S> load(Locale locale) {
    return SynchronousFuture<S>(lookupS(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>['en', 'id'].contains(locale.languageCode);

  @override
  bool shouldReload(_SDelegate old) => false;
}

S lookupS(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return SEn();
    case 'id':
      return SId();
  }

  throw FlutterError(
    'S.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
