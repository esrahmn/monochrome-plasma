.pragma library

// Process-wide toast owner lock so multiple Control Center panels (e.g. dual monitors)
// never spawn duplicate notification toast windows.
var ownerId = -1;
var listeners = [];

function notifyAll() {
    for (var i = 0; i < listeners.length; i++) {
        try {
            listeners[i]();
        } catch (e) {}
    }
}

function claim(id, onChange) {
    if (onChange && listeners.indexOf(onChange) === -1) {
        listeners.push(onChange);
    }
    if (ownerId === -1) {
        ownerId = id;
    }
    return ownerId === id;
}

function release(id, onChange) {
    var idx = listeners.indexOf(onChange);
    if (idx !== -1) {
        listeners.splice(idx, 1);
    }
    if (ownerId === id) {
        ownerId = -1;
        notifyAll();
    }
}
