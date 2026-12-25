// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <functional>
#include "minecraft/mod/ResourceFolderModel.h"

// A folder's list is there before its files were looked into, and until then a mod has no name and
// does not count as one. Goes on once all of them were.
inline void whenRead(ResourceFolderModel* model, QObject* context, std::function<void()> done)
{
    if (!model->hasPendingParseTasks()) {
        done();
        return;
    }
    QObject::connect(model, &ResourceFolderModel::parseFinished, context, [model, context, done = std::move(done)] { whenRead(model, context, done); },
                     Qt::ConnectionType(Qt::SingleShotConnection));
}
