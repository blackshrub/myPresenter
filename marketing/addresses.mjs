// Every address of the site and of the apps beside it, in one place.
import { languages } from './languages.mjs'

// An address in Indonesian, one in English, and below the folder of each other language the English name.
const each = (id, en) => Object.fromEntries(languages.map(({ code, path }) => [code, code === 'id' ? id : path + en.slice(1)]))
// These pages are in Indonesian and English only, so every other language leads to the English one.
const two = (id, en) => Object.fromEntries(languages.map(({ code }) => [code, code === 'id' ? id : en]))
export const homes = each('/id/', '/')
/** A page that this language has itself, and does not borrow from English. */
export const own = (paths, lang) => lang === 'en' || (paths[lang] ?? paths.en) !== paths.en
export const missionPages = two('/id/misi/', '/mission/')
// The real operator app with a real booth and sample data: tools/demo/public. It is not a page of this site.
export const demo = '/try/'
export const downloadPages = each('/id/download/', '/download/')
export const featurePages = two('/id/fitur/', '/features/')
export const guideHome = two('/id/panduan/', '/guide/')
export const comparePages = each('/id/perbandingan/', '/compare/')
export const remotePages = each('/id/remote/', '/remote/')
export const privacyPages = two('/id/privasi/', '/privacy/')
export const repository = 'https://github.com/blackshrub/myPresenter'
export const app = 'https://access.mypresenter.app/'
export const plan = 'https://plan.mypresenter.app/'
export const remote = 'https://remote.mypresenter.app/'
export const planStores = { android: 'https://play.google.com/store/apps/details?id=org.gkbj.myplan', ios: 'https://apps.apple.com/app/id6847911756' }
export const remoteStores = { android: 'https://play.google.com/store/apps/details?id=org.gkbj.presenter.remote', ios: 'https://apps.apple.com/app/id6848158462' }
// Every app beside the desktop app: where it opens in a browser, and its two stores.
export const apps = [
  { name: 'myPresenter', web: app },
  { name: 'myPlan', web: plan, ...planStores },
  { name: 'myPresenter Remote', web: remote, ...remoteStores }
]
