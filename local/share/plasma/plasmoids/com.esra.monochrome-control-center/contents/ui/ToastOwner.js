.pragma library

// Process-wide toast owner lock so multiple Control Center panels (e.g. dual monitors)
// never spawn duplicate notification toast windows, even across same-id applet reloads.
var seq = 1;
var ownerToken = -1;
var listeners = [];

function nextToken() {
    return seq++;
}

function notifyAll() {
    var snapshot = listeners.slice();
    for (var i = 0; i < snapshot.length; i++) {
        try {
            snapshot[i]();
        } catch (e) {}
    }
}

function claim(token, onChange) {
    if (onChange && listeners.indexOf(onChange) === -1) {
        listeners.push(onChange);
    }
    if (ownerToken === -1) {
        ownerToken = token;
    }
    return ownerToken === token;
}

function release(token, onChange) {
    if (onChange) {
        var idx = listeners.indexOf(onChange);
        if (idx !== -1) {
            listeners.splice(idx, 1);
        }
    }
    if (ownerToken === token) {
        ownerToken = -1;
        notifyAll();
    }
}
