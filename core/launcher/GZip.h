#pragma once
#include <QByteArray>
#include <QFile>

namespace GZip {

//! limit: the most bytes to unpack, 0 for any number
bool unzip(const QByteArray& compressedBytes, QByteArray& uncompressedBytes, qsizetype limit = 0);
bool zip(const QByteArray& uncompressedBytes, QByteArray& compressedBytes);
QString readGzFileByBlocks(QFile* source, std::function<bool(const QByteArray&)> handleBlock);

}  // namespace GZip
