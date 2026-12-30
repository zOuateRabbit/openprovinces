// Takes the loading screen (see index.html) away once the app has drawn its
// first frame. A file of its own: the website allows no script in the page.
window.addEventListener('flutter-first-frame', () => {
  document.getElementById('loading')?.remove();
});
