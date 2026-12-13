// SPDX-License-Identifier: GPL-3.0-only
#include "HdrOutput.h"
#ifdef Q_OS_WIN
#include <QtGui/private/qdxgihdrinfo_p.h>
#endif

void HdrOutput::poll()
{
#ifdef Q_OS_WIN
    if (!m_window)
        return;
    QDxgiHdrInfo info;
    const bool hdr = info.isHdrCapable(m_window);
    const QRhiSwapChainHdrInfo limits = info.queryHdrInfo(m_window);
    const qreal white = hdr ? qMax<qreal>(80, limits.sdrWhiteLevel) : 80;
    const qreal peak = hdr && limits.limitsType == QRhiSwapChainHdrInfo::LuminanceInNits
                           ? limits.limits.luminanceInNits.maxLuminance : 0;
    // Once for each time HDR comes on: a swap chain that stays 8-bit is left alone.
    if (!hdr)
        m_rebuilt = false;
    else if (m_formatKnown && !m_active && !m_rebuilt)
        rebuildGraphics();
    if (hdr == m_displayHdr && qFuzzyCompare(white, m_sdrWhite) && qFuzzyCompare(peak + 1, m_peak + 1))
        return;
    m_displayHdr = hdr;
    m_sdrWhite = white;
    m_peak = peak;
    // An scRGB swap chain on an SDR display: 1.0 is the display's white.
    if (m_layer)
        m_layer->setProperty("whiteScale", whiteNits() / 80.0);
    emit stateChanged();
#endif
}
