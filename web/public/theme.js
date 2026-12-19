// Set the palette before loading the stylesheet, including on a local file.
(() => {
  let theme = 'dark'
  try {
    if (localStorage.getItem('lira.theme') === 'light') theme = 'light'
  } catch { /* A private view can still switch themes for this page. */ }
  document.documentElement.dataset.theme = theme
  document.querySelector('meta[name=theme-color]').content = theme === 'dark' ? '#030609' : '#ffffff'
})()
