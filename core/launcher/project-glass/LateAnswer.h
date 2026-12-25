// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QMetaObject>
#include <QMutex>
#include <QThreadPool>
#include <utility>

// For work on places that may not react for a long time (a network folder that is off, a disk that
// is asleep). It cannot be stopped in the middle of a system call, and closing must not wait for
// it: so it runs on a pool that is never destroyed, may outlive the object that wanted it, and
// answers through one of these, held by a shared pointer.
template <typename T>
class LateAnswer {
public:
    explicit LateAnswer(T* object) : m_object(object) {}
    // From the object's destructor.
    void gone()
    {
        QMutexLocker lock(&m_mutex);
        m_object = nullptr;
    }
    // Calls answer(object) on the object's thread, if it is still there.
    template <typename Answer>
    void post(Answer answer)
    {
        QMutexLocker lock(&m_mutex);
        if (m_object)
            QMetaObject::invokeMethod(m_object, [object = m_object, answer = std::move(answer)] { answer(object); }, Qt::QueuedConnection);
    }

private:
    QMutex m_mutex;
    T* m_object;
};

// For a static pointer.
inline QThreadPool* newLatePool()
{
    auto* pool = new QThreadPool;
    pool->setMaxThreadCount(1);
    pool->setThreadPriority(QThread::LowPriority);
    return pool;
}
