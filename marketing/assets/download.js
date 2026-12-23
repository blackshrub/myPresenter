// The device only changes emphasis. A volunteer may be downloading for another computer.
const platform = navigator.userAgentData?.platform || navigator.platform || ''
if (/^Win/.test(platform)) document.documentElement.dataset.os = 'windows'
if (/^Mac/.test(platform) && navigator.maxTouchPoints < 2) document.documentElement.dataset.os = 'macos'
