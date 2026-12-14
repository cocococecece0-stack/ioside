// Filters help sections live as the user types in the search field.
// Pure DOM work: no network, no dependencies.
(function () {
  var input = document.getElementById('search');
  var sections = Array.prototype.slice.call(document.querySelectorAll('#sections section'));

  function applyFilter() {
    var needle = (input.value || '').trim().toLowerCase();
    sections.forEach(function (section) {
      var text = section.textContent.toLowerCase();
      var visible = !needle || text.indexOf(needle) !== -1;
      section.classList.toggle('hidden', !visible);
      if (!needle) return;
      section.querySelectorAll('details').forEach(function (item) {
        var hit = item.textContent.toLowerCase().indexOf(needle) !== -1;
        item.classList.toggle('hidden', !hit);
        if (hit) item.open = true;
      });
    });
  }

  if (input) input.addEventListener('input', applyFilter);
})();
