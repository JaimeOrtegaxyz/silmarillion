const $ = selector => document.querySelector(selector);
const video = $('video');
const chapters = $('#chapters');
const steps = $('#steps');
let chapter;
let activeStep;
let instrument = false;

// Local previews use the same original files as the release downloads.
if (location.protocol === 'file:') {
  $('#practice').href = '../../Course/Practice.zip';
  $('#full').href = '../../Course/Silmarillion.mp4';
}

function clock(seconds) {
  return `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, '0')}`;
}

for (const item of course) {
  const link = document.createElement('a');
  link.href = `#${item.id}`;
  const number = document.createElement('span');
  number.textContent = item.id;
  const duration = document.createElement('span');
  duration.textContent = clock(item.steps.length * 20);
  link.append(number, item.title, duration);
  chapters.append(link);
}

function showStep(index) {
  if (index === activeStep) return;
  activeStep = index;
  steps.querySelector('[aria-current]')?.removeAttribute('aria-current');
  steps.children[index].setAttribute('aria-current', 'step');
  $('#step').textContent = chapter.steps[index].title;
  $('#words').textContent = chapter.steps[index].text;
}

function loadVideo(position, resume) {
  const base = `media/${chapter.id}`;
  const rate = video.playbackRate;
  const captions = $('track').track.mode;
  $('#error').hidden = true;
  $('#next').hidden = true;
  video.poster = `${base}.jpg`;
  $('track').src = `${base}.vtt`;
  video.src = `${base}${instrument ? '-instrument' : ''}.mp4`;
  $('#fallback').href = video.src;
  video.load();
  // Before metadata arrives, currentTime sets the initial seek position.
  video.currentTime = position;
  video.playbackRate = rate;
  $('track').track.mode = captions;
  if (resume) video.play().catch(() => { /* Native controls remain available. */ });
}

function soundtrack(music) {
  if (music === instrument) return;
  instrument = music;
  $('#music').setAttribute('aria-pressed', String(music));
  $('#voice').setAttribute('aria-pressed', String(!music));
  loadVideo(video.currentTime, !video.paused);
}

function selectChapter(item) {
  chapter = item;
  activeStep = undefined;
  chapters.querySelector('[aria-current]')?.removeAttribute('aria-current');
  chapters.children[course.indexOf(item)].setAttribute('aria-current', 'page');
  $('#title').textContent = `${item.id} / ${item.title}`;
  document.title = `${item.title} | Silmarillion Studio`;
  // Both introductory chapters open the built-in Inlet preset.
  const previous = course.indexOf(item) >= 2 && course[course.indexOf(item) - 1];
  $('#start').hidden = !previous;
  if (previous) $('#start').href = `media/${previous.id}.json`;
  const sample = item.id === '08';
  $('#result').href = `media/${sample ? 'Break-Study' : item.id}.json`;
  $('#result').textContent = sample ? 'Sample sketch ↓' : 'Chapter sketch ↓';
  steps.replaceChildren();
  item.steps.forEach((step, index) => {
    const button = document.createElement('button');
    button.textContent = index + 1;
    button.title = `${clock(index * 20)} · ${step.title}`;
    button.setAttribute('aria-label', `Step ${index + 1}: ${button.title}`);
    button.onclick = () => {
      video.currentTime = index * 20;
      showStep(index);
      history.replaceState(null, '', `#${item.id}/${index + 1}`);
    };
    steps.append(button);
  });
}

function navigate() {
  const [id, step] = location.hash.slice(1).split('/');
  const item = course.find(c => c.id === id) || course[0];
  const index = Number.isInteger(+step) && step > 0 && step <= item.steps.length ? +step - 1 : 0;
  if (item !== chapter) {
    if (chapter && video.getBoundingClientRect().bottom < 0) $('#title').scrollIntoView();
    const resume = !video.paused;
    selectChapter(item);
    loadVideo(index * 20, resume);
  } else {
    video.currentTime = index * 20;
  }
  showStep(index);
}

$('#voice').onclick = () => soundtrack(false);
$('#music').onclick = () => soundtrack(true);
video.ontimeupdate = () => {
  if (!video.readyState) return;
  showStep(Math.min(chapter.steps.length - 1, Math.floor(video.currentTime / 20)));
};
video.onerror = () => { $('#error').hidden = false; };
video.onseeking = () => { $('#next').hidden = true; };
video.onended = () => {
  const next = course[course.indexOf(chapter) + 1];
  if (!next) return;
  $('#next').hidden = false;
  $('#next').textContent = `Next: ${next.title} →`;
  $('#next').onclick = () => {
    history.pushState(null, '', `#${next.id}`);
    navigate();
    video.play().catch(() => { /* A second tap may be required on mobile. */ });
  };
};
window.addEventListener('hashchange', navigate);
navigate();
