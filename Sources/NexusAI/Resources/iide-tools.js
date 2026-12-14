// IIde bundled JS toolkit.
// Loaded by MultiEngineCLIRunner before every `js <code>` evaluation,
// so these helpers are available in user scripts and agent run_cli calls.
(function () {
  'use strict';

  function lineStats(text) {
    var s = String(text == null ? '' : text);
    var lines = s.length === 0 ? 0 : s.split('\n').length;
    var words = s.split(/\s+/).filter(function (w) { return w.length > 0; }).length;
    return { lines: lines, words: words, chars: s.length };
  }

  function slugify(input) {
    var s = String(input == null ? '' : input).toLowerCase();
    return s.replace(/[^a-z0-9а-яё]+/g, '-').replace(/^-+|-+$/g, '');
  }

  function balanced(text) {
    var pairs = { ')': '(', ']': '[', '}': '{' };
    var stack = [];
    var str = String(text == null ? '' : text);
    for (var i = 0; i < str.length; i++) {
      var ch = str[i];
      if (ch === '(' || ch === '[' || ch === '{') {
        stack.push(ch);
      } else if (pairs[ch]) {
        if (stack.pop() !== pairs[ch]) return false;
      }
    }
    return stack.length === 0;
  }

  function countMatches(text, needle) {
    if (!needle) return 0;
    var hay = String(text == null ? '' : text);
    var count = 0;
    var idx = hay.indexOf(needle);
    while (idx !== -1) {
      count += 1;
      idx = hay.indexOf(needle, idx + needle.length);
    }
    return count;
  }

  function projectSummary() {
    var files = (typeof projectFiles !== 'undefined' && Array.isArray(projectFiles)) ? projectFiles : [];
    var byExt = {};
    files.forEach(function (f) {
      var ext = f.indexOf('.') >= 0 ? f.split('.').pop().toLowerCase() : '(без расширения)';
      byExt[ext] = (byExt[ext] || 0) + 1;
    });
    return { total: files.length, byExtension: byExt, files: files.slice(0, 50) };
  }

  globalThis.iideLineStats = lineStats;
  globalThis.iideSlugify = slugify;
  globalThis.iideBalanced = balanced;
  globalThis.iideCount = countMatches;
  globalThis.iideProjectSummary = projectSummary;
})();
