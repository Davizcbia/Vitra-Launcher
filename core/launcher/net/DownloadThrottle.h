// SPDX-License-Identifier: GPL-3.0-only
#pragma once

#include <QElapsedTimer>
#include <QtGlobal>
#include <algorithm>

// Total download speed limit ("DownloadSpeedLimit" setting, KiB/s, 0 = off),
// shared by every Net::Request: one token bucket refilled at the limit, with
// at most 250 ms of burst. A request that finds the bucket empty leaves the
// data in its (bounded) reply buffer and reads again shortly, so TCP slows the
// sender instead of anything being dropped. The requests waiting for their turn
// share what is in the bucket: taking all of it, the first in line would leave
// nothing for the others until their servers give up. Main thread only, like Request.
namespace Net::DownloadThrottle {

inline constexpr int retryMs = 25;
inline constexpr qint64 replyBufferBytes = 256 * 1024;
// When a server closes the connection after its last byte, Qt drops what still
// sits in its bounded buffers and the download fails. So the buffer opens for
// the end of a file: that much is received at once, but still read at the limit.
inline constexpr qint64 tailBytes = 4 * replyBufferBytes;

struct Bucket {
    QElapsedTimer clock;
    double tokens = 0;
    int waiting = 0;
};

inline Bucket& bucket()
{
    static Bucket instance;
    return instance;
}

// Held by a request from the moment it finds the bucket empty until it asks again.
struct Turn {
    Turn() { ++bucket().waiting; }
    ~Turn() { --bucket().waiting; }
    Q_DISABLE_COPY_MOVE(Turn)
};

// How many of `wanted` bytes a request that is not waiting may read now at
// `limitKiB` KiB/s.
inline qint64 take(qint64 wanted, int limitKiB)
{
    auto& b = bucket();
    const double rate = limitKiB * 1024.0;
    if (!b.clock.isValid()) {
        b.clock.start();
        b.tokens = rate * 0.1;
    }
    const double elapsed = static_cast<double>(b.clock.nsecsElapsed()) / 1e9;
    b.clock.restart();
    b.tokens = std::min(b.tokens + elapsed * rate, rate * 0.25);
    const qint64 allowed = std::clamp<qint64>(static_cast<qint64>(b.tokens / (b.waiting + 1)), 0, wanted);
    b.tokens -= static_cast<double>(allowed);
    return allowed;
}

}  // namespace Net::DownloadThrottle
