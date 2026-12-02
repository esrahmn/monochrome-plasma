document.querySelectorAll('.code').forEach(function (box) {
  var pre = box.querySelector('pre');
  var button = document.createElement('button');
  button.type = 'button';
  button.className = 'copy';
  button.textContent = 'Copy';
  button.addEventListener('click', function () {
    navigator.clipboard.writeText(pre.innerText.trim()).then(
      function () { button.textContent = 'Copied'; },
      function () { button.textContent = 'Select and copy'; }
    ).finally(function () {
      setTimeout(function () { button.textContent = 'Copy'; }, 1500);
    });
  });
  box.appendChild(button);
});
