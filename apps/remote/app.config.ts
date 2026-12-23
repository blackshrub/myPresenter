import fs from 'node:fs';
import path from 'node:path';
import type { ExpoConfig } from 'expo/config';
import { version } from './package.json';

const host = 'presenter.gkbj.org';
const projectId = '379428fe-a515-4721-8aa0-476995452495';
const identifier = 'org.gkbj.presenter.remote';
const cameraPermission = 'Scan the QR code from your booth or event invitation.';
const backgroundColor = '#242930';

// The Expo account that builds and updates the app: its name is in the file `expo-owner`, which is not in the repository.
const ownerFile = path.join(__dirname, 'expo-owner');
const owner = fs.existsSync(ownerFile) ? fs.readFileSync(ownerFile, 'utf8').trim() : undefined;

const config: ExpoConfig = {
  name: 'myPresenter Remote',
  slug: 'mypresenter-remote',
  owner,
  extra: { eas: { projectId } },
  updates: { url: 'https://u.expo.dev/' + projectId },
  runtimeVersion: { policy: 'fingerprint' },
  version,
  icon: './icon.png',
  userInterfaceStyle: 'dark',
  backgroundColor,
  ios: {
    bundleIdentifier: identifier,
    supportsTablet: false,
    config: { usesNonExemptEncryption: false },
    associatedDomains: ['applinks:' + host],
    infoPlist: { CFBundleDevelopmentRegion: 'en', CFBundleLocalizations: ['id', 'en'] },
  },
  android: {
    package: identifier,
    googleServicesFile: process.env.GOOGLE_SERVICES_JSON || './google-services.json',
    allowBackup: false,
    permissions: ['android.permission.VIBRATE'],
    blockedPermissions: ['android.permission.RECORD_AUDIO', 'android.permission.READ_EXTERNAL_STORAGE', 'android.permission.WRITE_EXTERNAL_STORAGE', 'android.permission.SYSTEM_ALERT_WINDOW'],
    intentFilters: [{
      action: 'VIEW',
      autoVerify: true,
      category: ['BROWSABLE', 'DEFAULT'],
      data: ['/....', '/..../'].map(pathPattern => ({ scheme: 'https', host, pathPattern })),
    }],
  },
  plugins: [
    ['expo-dev-client', { skipOnboarding: true, showMenuAtLaunch: false, toolsButton: false }],
    ['expo-camera', { cameraPermission, microphonePermission: false, recordAudioAndroid: false }],
    ['expo-image-picker', { cameraPermission, microphonePermission: false,
      photosPermission: 'Choose a photo of your Remote QR code.' }],
    'expo-localization', 'expo-secure-store',
    ['expo-notifications', {
      defaultChannel: 'get-ready',
      mode: process.env.EAS_BUILD_PROFILE === 'production' ? 'production' : 'development',
    }],
    ['expo-splash-screen', { backgroundColor, image: './splash.png', imageWidth: 80 }],
  ],
};
export default config;
