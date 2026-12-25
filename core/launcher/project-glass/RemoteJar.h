// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QByteArray>
#include <QList>
#include <QtEndian>
#include <functional>

// What a jar on a server says about itself, without the whole jar: a zip has its table of
// contents at the end, so the end, the table and the few metadata files are asked for (HTTP
// ranges). They are put together as a small zip, which ModScan.h reads like any other.
namespace RemoteJar {

inline constexpr qint64 Tail = 64 * 1024;

struct Entry {
    QByteArray record;  // in the table of contents
    QByteArray name;
    quint32 offset = 0, packed = 0;
};

inline quint16 u16(const QByteArray& b, qsizetype at) { return at >= 0 && at + 2 <= b.size() ? qFromLittleEndian<quint16>(b.constData() + at) : 0; }
inline quint32 u32(const QByteArray& b, qsizetype at) { return at >= 0 && at + 4 <= b.size() ? qFromLittleEndian<quint32>(b.constData() + at) : 0; }

// The table's place in the file, from the file's last bytes. False: no zip, or one over 4 GB.
inline bool table(const QByteArray& tail, quint32* offset, quint32* size)
{
    const auto at = tail.lastIndexOf(QByteArray("PK\x05\x06", 4));
    if (at < 0 || at + 22 > tail.size()) return false;
    *size = u32(tail, at + 12);
    *offset = u32(tail, at + 16);
    return *offset != 0xffffffff && *size != 0xffffffff && *size > 0 && *size < 32 * 1024 * 1024;
}

inline QList<Entry> entries(const QByteArray& table, const std::function<bool(const QString&)>& want)
{
    QList<Entry> found;
    for (qsizetype at = 0; at + 46 <= table.size() && u32(table, at) == 0x02014b50;) {
        const qsizetype length = 46 + u16(table, at + 28) + u16(table, at + 30) + u16(table, at + 32);
        if (at + length > table.size()) break;
        Entry e{ table.mid(at, length), table.mid(at + 46, u16(table, at + 28)), u32(table, at + 42), u32(table, at + 20) };
        if (e.packed < 4 * 1024 * 1024 && want(QString::fromUtf8(e.name))) found << e;
        at += length;
    }
    return found;
}

// How much to ask for from an entry's offset on: its own header can be longer than the table says.
inline qint64 reach(const Entry& e) { return 30 + e.name.size() + 1024 + qint64(e.packed); }

// The entries and what was read from each one's offset on, as a zip. Empty: something does not add up.
inline QByteArray pack(const QList<Entry>& entries, const QList<QByteArray>& parts)
{
    QByteArray zip, list;
    if (entries.size() != parts.size()) return {};
    for (qsizetype i = 0; i < entries.size(); ++i) {
        const QByteArray& part = parts[i];
        if (u32(part, 0) != 0x04034b50) return {};
        const qsizetype length = 30 + u16(part, 26) + u16(part, 28) + qsizetype(entries[i].packed);
        if (length > part.size()) return {};
        QByteArray record = entries[i].record;
        qToLittleEndian<quint32>(quint32(zip.size()), record.data() + 42);
        zip += part.left(length);
        list += record;
    }
    QByteArray end(22, '\0');
    end.replace(0, 4, QByteArray("PK\x05\x06", 4));
    qToLittleEndian<quint16>(quint16(entries.size()), end.data() + 8);
    qToLittleEndian<quint16>(quint16(entries.size()), end.data() + 10);
    qToLittleEndian<quint32>(quint32(list.size()), end.data() + 12);
    qToLittleEndian<quint32>(quint32(zip.size()), end.data() + 16);
    return zip + list + end;
}

}  // namespace RemoteJar
