// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QList>
#include <QRegularExpression>
#include <QString>
#include <QStringList>

// Does a mod's version lie in the range another mod asks for? Two ways of writing it:
// Fabric and Quilt (">=0.5.0 <0.6", "~1.2", "^2", "1.20.x", "*") and Forge / NeoForge, which
// use Maven's ("[1.2,2.0)", "[47,)").
//
// What cannot be read (a version that is not a number, "${version}" left in by the build) is
// Unknown and never stands in the way: the loader itself has the last word.
namespace ModVersions {

enum class Style { Fabric, Maven };
enum class Fit { Yes, TooNew, TooOld, Unknown };

// Numbers, then what comes after "-" (a version before the finished one). "+..." does not count.
struct Version {
    QList<qint64> numbers;
    QStringList before;
    bool early = false;  // there was a "-"; with nothing after it, earlier than anything else
    bool valid = false;
};

inline Version parse(const QString& text)
{
    Version v;
    QString s = text.trimmed();
    if (const auto plus = s.indexOf('+'); plus >= 0) s.truncate(plus);
    const auto dash = s.indexOf('-');
    if (dash >= 0) {
        v.early = true;
        v.before = s.mid(dash + 1).split('.', Qt::SkipEmptyParts);
        s.truncate(dash);
    }
    if (s.isEmpty()) return v;
    for (const auto& part : s.split('.')) {
        bool ok = false;
        const auto n = part.toLongLong(&ok);
        if (!ok || n < 0) return v;
        v.numbers << n;
    }
    v.valid = true;
    return v;
}

inline int compare(const Version& a, const Version& b)
{
    for (qsizetype i = 0; i < qMax(a.numbers.size(), b.numbers.size()); ++i)
        if (const auto x = a.numbers.value(i), y = b.numbers.value(i); x != y) return x < y ? -1 : 1;
    if (a.early != b.early) return a.early ? -1 : 1;
    for (qsizetype i = 0; i < qMax(a.before.size(), b.before.size()); ++i) {
        if (i >= a.before.size()) return -1;
        if (i >= b.before.size()) return 1;
        bool na = false, nb = false;
        const auto x = a.before[i].toLongLong(&na), y = b.before[i].toLongLong(&nb);
        if (na != nb) return na ? -1 : 1;
        if (const int c = na ? (x < y ? -1 : x > y ? 1 : 0) : QString::compare(a.before[i], b.before[i]); c) return c < 0 ? -1 : 1;
    }
    return 0;
}

// Forge's versions are often no plain numbers ("1.20.1-4.3.0", "9.2.14-beta"): word by word, as Maven does.
inline int compareMaven(const QString& a, const QString& b)
{
    static const QRegularExpression word(QStringLiteral("\\d+|[A-Za-z]+"));
    const auto words = [](QString s) {
        if (const auto plus = s.indexOf('+'); plus >= 0) s.truncate(plus);
        QStringList out;
        for (auto it = word.globalMatch(s); it.hasNext();) out << it.next().captured().toLower();
        return out;
    };
    // Words before "finished": alpha < beta < milestone < rc < snapshot < (nothing) < any other.
    const auto rank = [](const QString& s) {
        static const QStringList order{ "alpha", "beta", "milestone", "rc", "snapshot", "", "sp" };
        const QString full = s == "a" ? "alpha" : s == "b" ? "beta" : s == "m" ? "milestone" : s == "cr" || s == "pre" ? "rc" : s == "ga" || s == "final" || s == "release" ? "" : s;
        const auto at = order.indexOf(full);
        return at < 0 ? int(order.size()) : int(at);
    };
    const auto x = words(a), y = words(b);
    for (qsizetype i = 0; i < qMax(x.size(), y.size()); ++i) {
        const QString p = x.value(i), q = y.value(i);
        const bool pn = !p.isEmpty() && p[0].isDigit(), qn = !q.isEmpty() && q[0].isDigit();
        if ((pn || p.isEmpty()) && (qn || q.isEmpty())) {
            if (const auto m = p.toLongLong(), n = q.toLongLong(); m != n) return m < n ? -1 : 1;
        } else if (pn != qn) {
            // A number comes after any word, also after none.
            return pn ? 1 : -1;
        } else if (const int c = rank(p) - rank(q); c) {
            return c < 0 ? -1 : 1;
        } else if (rank(p) > 6 && p != q) {
            return p < q ? -1 : 1;
        }
    }
    return 0;
}

// One condition of Fabric's kind, without spaces.
inline Fit fitsOne(QString condition, const Version& have)
{
    static const QRegularExpression sign(QStringLiteral("^(>=|<=|>|<|=|~|\\^)?(.*)$"));
    const auto match = sign.match(condition.trimmed());
    const QString op = match.captured(1);
    QString wanted = match.captured(2).trimmed();
    if (wanted.isEmpty() || wanted == "*" || wanted == "x" || wanted == "X") return Fit::Yes;
    // 1.20.x: 1.20 and everything up to 1.21
    static const QRegularExpression open(QStringLiteral("^([\\d.]+?)\\.[xX*](?:\\..*)?$"));
    const auto any = open.match(wanted);
    if (any.hasMatch()) wanted = any.captured(1) + (op.isEmpty() || op == "=" || op == ">=" ? "-" : "");
    const Version limit = parse(wanted);
    if (!limit.valid) return Fit::Unknown;
    const int c = compare(have, limit);
    // The first version that is past the last number that counts.
    const auto below = [&](qsizetype count) {
        Version end;
        end.numbers = limit.numbers.mid(0, count);
        while (end.numbers.size() < count) end.numbers << 0;
        if (!end.numbers.isEmpty()) ++end.numbers.last();
        end.early = true;
        return compare(have, end) < 0;
    };
    if (op == ">=") return c >= 0 ? Fit::Yes : Fit::TooOld;
    if (op == ">") return c > 0 ? Fit::Yes : Fit::TooOld;
    if (op == "<=") return c <= 0 ? Fit::Yes : Fit::TooNew;
    if (op == "<") return c < 0 ? Fit::Yes : Fit::TooNew;
    if (op == "~" || op == "^") return c < 0 ? Fit::TooOld : below(op == "^" ? 1 : 2) ? Fit::Yes : Fit::TooNew;
    if (any.hasMatch()) return c < 0 ? Fit::TooOld : below(limit.numbers.size()) ? Fit::Yes : Fit::TooNew;
    return c == 0 ? Fit::Yes : c < 0 ? Fit::TooOld : Fit::TooNew;
}

inline Fit fitsFabric(const QString& range, const QString& version)
{
    const Version have = parse(version);
    if (!have.valid) return Fit::Unknown;
    // ">= 1.2" is written with a space as well.
    static const QRegularExpression gap(QStringLiteral("([<>=~^])\\s+(?=[\\dxX*])"));
    QString text = range;
    text.replace(gap, QStringLiteral("\\1"));
    bool unknown = false;
    for (const auto& condition : text.split(QRegularExpression(QStringLiteral("[\\s,]+")), Qt::SkipEmptyParts)) {
        const Fit fit = fitsOne(condition, have);
        if (fit == Fit::TooNew || fit == Fit::TooOld) return fit;
        if (fit == Fit::Unknown) unknown = true;
    }
    return unknown ? Fit::Unknown : Fit::Yes;
}

inline Fit fitsMaven(const QString& range, const QString& version)
{
    const QString text = range.trimmed();
    static const QRegularExpression part(QStringLiteral("([\\[(])\\s*([^,\\[\\]()]*?)\\s*(,\\s*([^,\\[\\]()]*?)\\s*)?([\\])])"));
    static const QRegularExpression numbered(QStringLiteral("^\\D{0,3}\\d"));
    if (!numbered.match(version).hasMatch()) return Fit::Unknown;
    bool some = false, old = false;
    for (auto it = part.globalMatch(text); it.hasNext();) {
        const auto m = it.next();
        some = true;
        const QString low = m.captured(2), high = m.captured(4);
        const bool pair = !m.captured(3).isEmpty();
        if (low.contains('$') || high.contains('$')) return Fit::Unknown;
        if (!low.isEmpty()) {
            const int c = compareMaven(version, low);
            if (c < 0 || (c == 0 && m.captured(1) == "(")) { old = true; continue; }
            if (!pair && c > 0) continue;
        }
        if (!high.isEmpty()) {
            const int c = compareMaven(version, high);
            if (c > 0 || (c == 0 && m.captured(5) == ")")) continue;
        }
        return Fit::Yes;
    }
    // A bare version is only a wish.
    if (!some) return Fit::Yes;
    return old ? Fit::TooOld : Fit::TooNew;
}

// One of several ranges is enough.
inline Fit fits(const QStringList& ranges, const QString& version, Style style)
{
    if (ranges.isEmpty()) return Fit::Yes;
    bool unknown = false, newer = false;
    for (const auto& range : ranges) {
        const Fit fit = style == Style::Maven ? fitsMaven(range, version) : fitsFabric(range, version);
        if (fit == Fit::Yes) return fit;
        if (fit == Fit::Unknown) unknown = true;
        if (fit == Fit::TooNew) newer = true;
    }
    return unknown ? Fit::Unknown : newer ? Fit::TooNew : Fit::TooOld;
}

// Whether the range says from where on: an earlier version may then lie outside it.
inline bool startsSomewhere(const QStringList& ranges, Style style)
{
    for (const auto& range : ranges) {
        const QString r = range.trimmed();
        if (style == Style::Maven) {
            static const QRegularExpression from(QStringLiteral("[\\[(]\\s*[^,\\s\\])]"));
            if (from.match(r).hasMatch()) return true;
        } else {
            static const QRegularExpression gap(QStringLiteral("([<>=~^])\\s+(?=[\\dxX*])"));
            for (const auto& condition : QString(r).replace(gap, QStringLiteral("\\1")).split(' ', Qt::SkipEmptyParts))
                if (!condition.startsWith('<') && condition != "*") return true;
        }
    }
    return false;
}

}  // namespace ModVersions
