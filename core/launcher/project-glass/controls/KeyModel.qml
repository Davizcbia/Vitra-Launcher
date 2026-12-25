// SPDX-License-Identifier: GPL-3.0-only
import QtQml.Models

// A list of keys as a model (role "key"). A new list inserts, removes and moves rows, so every
// other item lives on; a plain array as the model makes all of them anew at each change.
ListModel {
    id: keyModel
    property var keys: []
    onKeysChanged: {
        var wanted = {}, have = []
        keys.forEach(function(key) { wanted[key] = true })
        for (var i = count - 1; i >= 0; i--) {
            var key = get(i).key
            if (wanted[key]) have.unshift(key); else remove(i)
        }
        keys.forEach(function(key, n) {
            if (have[n] === key) return
            // The row here has moved down: one move instead of one for each row after it.
            if (have[n + 1] === key) {
                var gone = have.splice(n, 1)[0], to = Math.min(keys.indexOf(gone), have.length)
                have.splice(to, 0, gone)
                move(n, to, 1)
                return
            }
            var from = have.indexOf(key, n)
            if (from < 0) insert(n, { key: key })
            else { have.splice(from, 1); move(from, n, 1) }
            have.splice(n, 0, key)
        })
    }
}
