// SPDX-License-Identifier: GPL-3.0-only
#include "LauncherSkin.h"

#include <QApplication>
#include <QAbstractButton>
#include <QComboBox>
#include <QElapsedTimer>
#include <QFileDialog>
#include <QFormLayout>
#include <QGridLayout>
#include <QGroupBox>
#include <QIcon>
#include <QInputDialog>
#include <QLabel>
#include <QLineEdit>
#include <QMessageBox>
#include <QMouseEvent>
#include <QPainter>
#include <QPainterPath>
#include <QPointer>
#include <QProgressBar>
#include <QPushButton>
#include <QToolButton>
#include <QRegularExpression>
#include <QScreen>
#include <QSet>
#include <QSettings>
#include <QTimer>
#include <QVBoxLayout>
#include <QWindow>
#include <QWizard>
#include <algorithm>
#include <cmath>
#include <numbers>

#include "BuildConfig.h"

namespace {

constexpr int sheetPadding = 24;
constexpr int sheetRadius = 24;
constexpr int titleHeight = 28;
constexpr int titleGap = 12;
constexpr int resizeBorder = 8;

struct Look {
    QColor accent{ 0x0A, 0x84, 0xFF };
    bool dark = true;
} look;

QPointer<QWindow> host;
std::function<void(bool)> modalChanged;
QString sheet;

// Text on the accent colour (accentButtonText in Main.qml).
QColor onAccent()
{
    const auto linear = [](double v) { return v <= 0.04045 ? v / 12.92 : std::pow((v + 0.055) / 1.055, 2.4); };
    const double luminance =
        0.2126 * linear(look.accent.redF()) + 0.7152 * linear(look.accent.greenF()) + 0.0722 * linear(look.accent.blueF());
    return luminance > 0.5 ? QColor(0x10, 0x18, 0x20) : QColor(Qt::white);
}

// Continuous corners, the same contour as ContinuousClip.qml: a cubic
// superellipse that spans 1.5 times the radius.
QPainterPath sheetPath(const QRectF& r, double radius)
{
    const double e = std::min({ radius * 1.5, r.width() / 2, r.height() / 2 });
    constexpr int steps = 24;
    QPolygonF points;
    // From the vertical side to the horizontal one, or back.
    const auto corner = [&](double cx, double cy, double sx, double sy, bool fromSide) {
        for (int i = 0; i <= steps; ++i) {
            const double t = (fromSide ? steps - i : i) * std::numbers::pi / 2 / steps;
            points << QPointF(cx + sx * e * std::pow(std::max(0.0, std::sin(t)), 2.0 / 3),
                              cy + sy * e * std::pow(std::max(0.0, std::cos(t)), 2.0 / 3));
        }
    };
    corner(r.right() - e, r.top() + e, 1, -1, false);
    corner(r.right() - e, r.bottom() - e, 1, 1, true);
    corner(r.left() + e, r.bottom() - e, -1, 1, false);
    corner(r.left() + e, r.top() + e, -1, -1, true);
    QPainterPath path;
    path.addPolygon(points);
    path.closeSubpath();
    return path;
}

// What a progress bar shows between two values, and the sliding part while the
// end is unknown.
class BarMotion final : public QObject {
   public:
    explicit BarMotion(QProgressBar* bar) : QObject(bar), m_bar(bar)
    {
        setObjectName("skinBarMotion");
        m_clock.start();
        m_step.start();
        m_timer.setInterval(16);
        // A hidden bar is never painted, so paint() could not stop the timer.
        connect(&m_timer, &QTimer::timeout, this, [this] { m_bar->isVisible() ? m_bar->update() : m_timer.stop(); });
    }
    static BarMotion* of(QProgressBar* bar)
    {
        auto* found = static_cast<BarMotion*>(bar->findChild<QObject*>("skinBarMotion", Qt::FindDirectChildrenOnly));
        return found ? found : new BarMotion(bar);
    }
    void paint()
    {
        const double low = m_bar->minimum(), high = m_bar->maximum();
        const bool unknown = high <= low;
        const double target = unknown ? 0 : std::clamp((m_bar->value() - low) / (high - low), 0.0, 1.0);
        const double passed = std::min(0.1, m_step.restart() / 1000.0);
        m_shown = target < m_shown ? target : m_shown + (target - m_shown) * (1 - std::exp(-passed * 14));
        if (target - m_shown < 0.001)
            m_shown = target;

        QPainter p(m_bar);
        p.setRenderHint(QPainter::Antialiasing);
        const QRectF track(0, (m_bar->height() - 6) / 2.0, m_bar->width(), 6);
        p.setPen(Qt::NoPen);
        p.setBrush(look.dark ? QColor(255, 255, 255, 38) : QColor(0, 0, 0, 26));
        p.drawRoundedRect(track, 3, 3);
        p.setBrush(look.accent);
        if (unknown) {
            // Back and forth, slowing down at both ends (macOS).
            const double part = std::max(24.0, track.width() * 0.3);
            const double at = 0.5 - 0.5 * std::cos(static_cast<double>(m_clock.elapsed()) / 2400.0 * 2 * std::numbers::pi);
            p.drawRoundedRect(QRectF(track.x() + (track.width() - part) * at, track.y(), part, 6), 3, 3);
        } else if (m_shown > 0) {
            p.drawRoundedRect(QRectF(track.x(), track.y(), std::max(6.0, track.width() * m_shown), 6), 3, 3);
        }
        if (!unknown && m_shown == target)
            m_timer.stop();
        else if (!m_timer.isActive())
            m_timer.start();
    }

   private:
    QProgressBar* m_bar;
    QTimer m_timer;
    QElapsedTimer m_clock, m_step;
    double m_shown = 0;
};

// One per dialog.
class SkinFrame final : public QObject {
   public:
    explicit SkinFrame(QDialog* dialog) : QObject(dialog) { setObjectName("skinFrame"); }
    static SkinFrame* of(const QObject* dialog)
    {
        return static_cast<SkinFrame*>(dialog->findChild<QObject*>("skinFrame", Qt::FindDirectChildrenOnly));
    }
    bool moved = false;  // by the user: no longer centred
    bool centring = false;
    bool sizable = false;
    Qt::Edges edges;
};

class SkinFilter final : public QObject {
   public:
    using QObject::QObject;

    bool eventFilter(QObject* object, QEvent* event) override
    {
        switch (event->type()) {
            case QEvent::Create:
                // Sent while the dialog is under construction, before it has a
                // native window: the moment its frame can go without a trace.
                if (auto* widget = asWidget(object); widget && widget->windowType() == Qt::Dialog) {
                    widget->overrideWindowFlags(widget->windowFlags() | Qt::FramelessWindowHint);
                    widget->setAttribute(Qt::WA_TranslucentBackground);
                }
                return false;
            case QEvent::Polish:
                if (auto* dialog = asSheet(object))
                    adopt(dialog);
                return false;
            case QEvent::Paint:
                if (auto* bar = qobject_cast<QProgressBar*>(object)) {
                    BarMotion::of(bar)->paint();
                    return true;
                }
                if (auto* button = qobject_cast<QAbstractButton*>(object))
                    dropLetter(button);
                if (auto* button = qobject_cast<QAbstractButton*>(object); button && hasRim(button) && (adopted(button->window()) || button->window()->inherits("InstanceWindow"))) {
                    object->event(event);  // not through this filter again
                    paintRim(button);
                    return true;
                }
                if (auto* dialog = adopted(object))
                    paint(dialog);
                return false;
            case QEvent::Show:
                if (auto* dialog = adopted(object); dialog && !event->spontaneous())
                    shown(dialog);
                return false;
            case QEvent::Hide:
                if (!event->spontaneous())
                    modalGone(object);
                return false;
            case QEvent::Resize:
                if (auto* dialog = adopted(object)) {
                    centre(dialog);
                    dialog->update();
                }
                return false;
            case QEvent::WindowTitleChange:
                if (auto* dialog = adopted(object)) {
                    setMargins(dialog);
                    dialog->update();
                }
                return false;
            case QEvent::Enter:
                // Children would keep the resize cursor of the border.
                if (auto* widget = asWidget(object); widget && !widget->isWindow())
                    if (auto* dialog = adopted(widget->window()))
                        setEdges(dialog, {});
                return false;
            case QEvent::MouseMove:
                if (auto* dialog = adopted(object)) {
                    auto* mouse = static_cast<QMouseEvent*>(event);
                    if (mouse->buttons() == Qt::NoButton)
                        setEdges(dialog, edgesAt(dialog, mouse->position()));
                }
                return false;
            case QEvent::MouseButtonPress:
                if (auto* dialog = adopted(object)) {
                    auto* mouse = static_cast<QMouseEvent*>(event);
                    auto* window = dialog->windowHandle();
                    if (mouse->button() != Qt::LeftButton || !window)
                        return false;
                    SkinFrame::of(dialog)->moved = true;
                    if (const auto edges = edgesAt(dialog, mouse->position()))
                        window->startSystemResize(edges);
                    else
                        window->startSystemMove();
                    return true;
                }
                return false;
            default:
                return false;
        }
    }

   private:
    static QWidget* asWidget(QObject* object) { return object->isWidgetType() ? static_cast<QWidget*>(object) : nullptr; }
    static QDialog* asSheet(QObject* object)
    {
        auto* widget = asWidget(object);
        if (!widget || !widget->isWindow())
            return nullptr;
        // Not the system's file dialogs, nor the setup wizard, which draws its own pages.
        auto* dialog = qobject_cast<QDialog*>(widget);
        return dialog && !qobject_cast<QFileDialog*>(dialog) && !qobject_cast<QWizard*>(dialog) ? dialog : nullptr;
    }
    static QDialog* adopted(QObject* object)
    {
        auto* widget = asWidget(object);
        return widget && widget->isWindow() && SkinFrame::of(widget) ? qobject_cast<QDialog*>(widget) : nullptr;
    }

    static void adopt(QDialog* dialog)
    {
        if (SkinFrame::of(dialog))
            return;
        auto* frame = new SkinFrame(dialog);
        if (auto* box = qobject_cast<QMessageBox*>(dialog))
            box->setIconPixmap({});  // The launcher's sheets say it in words.
        else
            frame->sizable = !qobject_cast<QInputDialog*>(dialog) && dialog->objectName() != "ProgressDialog" &&
                             !dynamic_cast<LauncherSkin::Progress*>(dialog);
        dialog->setSizeGripEnabled(false);
        dialog->setMouseTracking(frame->sizable);
        setMargins(dialog);
    }

    // The light on a button's rim: buttonrim.frag and ButtonRim in Main.qml.
    // The instance window is no dialog, but its buttons look the same: no "(&C)".
    static void dropLetter(QAbstractButton* button)
    {
        static const QRegularExpression letter(QStringLiteral("\\s*\\(&?[A-Z]\\)$"));
        if (button->window()->inherits("InstanceWindow") && button->text().contains(letter))
            button->setText(button->text().remove(letter));
    }
    static bool hasRim(QAbstractButton* button)
    {
        if (const auto* push = qobject_cast<QPushButton*>(button))
            return !push->isFlat();
        if (button->objectName() == "launchButton")
            return true;
        return qobject_cast<QToolButton*>(button) && button->parentWidget() && button->parentWidget()->inherits("WideBar");
    }
    static void paintRim(QAbstractButton* button)
    {
        const auto* push = qobject_cast<QPushButton*>(button);
        const bool primary = button->isEnabled() && ((push && push->isDefault()) || button->property("primary").toBool());
        const auto shade = [&](int end, int side) {
            QLinearGradient light(0, 0, 0, button->height());
            const int base = primary || look.dark ? 255 : 0;
            for (int i = 0; i <= 8; ++i) {
                const double at = i / 8.0, far = std::abs(at * 2 - 1);
                light.setColorAt(at, QColor(base, base, base, static_cast<int>(side + (end - side) * far * far * far)));
            }
            return light;
        };
        QPainter p(button);
        p.setRenderHint(QPainter::Antialiasing);
        p.setPen(QPen(primary ? shade(0x47, 0x0D) : look.dark ? shade(0x33, 0x0D) : shade(0x14, 0x0F), 1));
        const QRectF rim = QRectF(button->rect()).adjusted(0.5, 0.5, -0.5, -0.5);
        p.drawRoundedRect(rim, rim.height() / 2, rim.height() / 2);
    }

    // Room for the title, and the launcher's 24 px on every side whatever
    // margins the dialog's own layout has.
    static void setMargins(QDialog* dialog)
    {
        QMargins own;
        if (auto* layout = dialog->layout())
            own = layout->contentsMargins();
        const int top = sheetPadding + (dialog->windowTitle().isEmpty() ? 0 : titleHeight + titleGap);
        const QMargins wanted(std::max(0, sheetPadding - own.left()), std::max(0, top - own.top()),
                              std::max(0, sheetPadding - own.right()), std::max(0, sheetPadding - own.bottom()));
        if (dialog->contentsMargins() != wanted)
            dialog->setContentsMargins(wanted);
    }

    // Qt's own button texts (no Qt translation is shipped) in the launcher's
    // language, and no "(&C)" letters: the launcher's buttons have none.
    static void nameButtons(QDialog* dialog)
    {
        static const QRegularExpression letter(QStringLiteral("\\s*\\(&\\w\\)"));
        const auto plain = [](QString text) { return text.remove(letter); };
        for (auto* label : dialog->findChildren<QLabel*>())
            if (label->buddy() && label->text().contains(letter))
                label->setText(plain(label->text()));
        // Form labels level with one-line fields (Qt sets them a little higher).
        for (auto* form : dialog->findChildren<QFormLayout*>()) {
            for (int row = 0; row < form->rowCount(); ++row) {
                auto* label = form->itemAt(row, QFormLayout::LabelRole);
                auto* field = form->itemAt(row, QFormLayout::FieldRole);
                if (label && field && label->widget() && field->sizeHint().height() <= 44)
                    label->widget()->setMinimumHeight(field->sizeHint().height());
            }
        }
        // Spin boxes ignore the padding of their style sheet.
        for (auto* field : dialog->findChildren<QLineEdit*>("qt_spinbox_lineedit"))
            field->setTextMargins(8, 0, 8, 0);
        for (auto* box : dialog->findChildren<QGroupBox*>())
            if (box->title().contains(letter))
                box->setTitle(plain(box->title()));
        for (auto* button : dialog->findChildren<QAbstractButton*>())
            if (button->text().contains(letter))
                button->setText(plain(button->text()));
        for (auto* button : dialog->findChildren<QPushButton*>()) {
            QString text = button->text();
            if (!text.contains("&&"))
                text.remove('&');
            if (button->parentWidget() && button->parentWidget()->inherits("QDialogButtonBox")) {
                if (text == "Show Details...")
                    text = "Show Details…";
                text = QCoreApplication::translate("ProjectGlass", text.toUtf8().constData());
            }
            if (text != button->text())
                button->setText(text);
            // QMessageBox's details button measures itself without the style sheet,
            // and a full row would squeeze the buttons below their text.
            button->ensurePolished();
            if (const int wanted = button->fontMetrics().horizontalAdvance(text) + 4; wanted > 52)
                button->setStyleSheet(QString("min-width: %1px;").arg(wanted));
        }
    }

    // Message boxes and prompts size themselves to their text, however short.
    static void widen(QDialog* dialog)
    {
        if (auto* box = qobject_cast<QMessageBox*>(dialog)) {
            for (auto* label : box->findChildren<QLabel*>(QString(), Qt::FindDirectChildrenOnly)) {
                label->setContentsMargins(0, 0, 0, 0);
                if (label->objectName() == "qt_msgboxex_icon_label")
                    label->hide();
            }
            if (auto* grid = qobject_cast<QGridLayout*>(box->layout()); grid && !grid->property("skinWidth").toBool()) {
                grid->setProperty("skinWidth", true);
                grid->setVerticalSpacing(12);
                // The text starts where the title does, not beside a missing icon.
                grid->setHorizontalSpacing(0);
                for (int i = 0; i < grid->count(); ++i)
                    if (auto* spacer = grid->itemAt(i)->spacerItem())
                        spacer->changeSize(0, 0);
                for (int column = 0; column < grid->columnCount(); ++column)
                    grid->setColumnStretch(column, column == 0 ? 0 : 1);
                grid->addItem(new QSpacerItem(372, 0), grid->rowCount(), 0, 1, std::max(1, grid->columnCount()));
            }
            // Without a default, the first button of the row would look like one;
            // with the default action last, that is the refusing one.
            if (!box->defaultButton()) {
                for (auto role : { QMessageBox::YesRole, QMessageBox::AcceptRole }) {
                    for (auto* button : box->buttons())
                        if (auto* push = qobject_cast<QPushButton*>(button); push && !box->defaultButton() && box->buttonRole(button) == role)
                            box->setDefaultButton(push);
                }
            }
        } else if (qobject_cast<QInputDialog*>(dialog)) {
            for (auto* field : dialog->findChildren<QLineEdit*>())
                if (!qobject_cast<QComboBox*>(field->parentWidget()))
                    field->setMinimumWidth(372);
            if (auto* layout = dialog->layout())
                layout->setSpacing(12);
        }
    }

    // A dialog owned by a minimized or hidden window would not be seen at all.
    static bool hostShown() { return host && host->isVisible() && !(host->windowStates() & Qt::WindowMinimized); }

    void shown(QDialog* dialog)
    {
        if (dialog->testAttribute(Qt::WA_DontShowOnScreen))
            return;
        setMargins(dialog);
        nameButtons(dialog);
        widen(dialog);
        SkinFrame::of(dialog)->moved = false;
        if (auto* window = dialog->windowHandle(); window && hostShown() && !dialog->parentWidget())
            window->setTransientParent(host);
        if (auto* screen = dialog->screen()) {
            const QSize room = screen->availableSize() - QSize(40, 40);
            if (dialog->height() > room.height() || dialog->width() > room.width())
                dialog->resize(dialog->size().boundedTo(room));
        }
        centre(dialog);
        if (dialog->isModal() && !m_modal.contains(dialog)) {
            connect(dialog, &QObject::destroyed, this, &SkinFilter::modalGone);
            m_modal.insert(dialog);
            notify();
        }
    }

    // On the launcher's window, also while the dialog grows.
    static void centre(QDialog* dialog)
    {
        auto* frame = SkinFrame::of(dialog);
        if (frame->moved || frame->centring || !hostShown())
            return;
        frame->centring = true;
        const QRect area = host->geometry();
        QPoint at = area.center() - QPoint(dialog->width() / 2, dialog->height() / 2);
        if (auto* screen = host->screen()) {
            const QRect room = screen->availableGeometry();
            if (room.intersects(area)) {
                at.setX(std::max(room.left(), std::min(at.x(), room.right() - dialog->width())));
                at.setY(std::max(room.top(), std::min(at.y(), room.bottom() - dialog->height())));
            }
        }
        dialog->move(at);
        frame->centring = false;
    }

    static void paint(QDialog* dialog)
    {
        QPainter p(dialog);
        p.setRenderHint(QPainter::Antialiasing);
        const QRectF area(dialog->rect());
        p.fillPath(sheetPath(area, sheetRadius), look.dark ? QColor(0x2B, 0x2B, 0x2B) : QColor(0xF6, 0xF6, 0xF6));
        p.setPen(QPen(look.dark ? QColor(255, 255, 255, 31) : QColor(0, 0, 0, 20), 1));
        p.drawPath(sheetPath(area.adjusted(0.5, 0.5, -0.5, -0.5), sheetRadius));
        if (dialog->windowTitle().isEmpty())
            return;
        QFont font = QApplication::font();
        font.setPixelSize(20);
        font.setBold(true);
        p.setFont(font);
        p.setPen(look.dark ? QColor(0xF5, 0xF5, 0xF7) : QColor(0x1D, 0x1D, 0x1F));
        const QRect line(sheetPadding, sheetPadding - 2, dialog->width() - 2 * sheetPadding, titleHeight);
        p.drawText(line, Qt::AlignLeft | Qt::AlignVCenter, QFontMetrics(font).elidedText(dialog->windowTitle(), Qt::ElideRight, line.width()));
    }

    static Qt::Edges edgesAt(QDialog* dialog, const QPointF& at)
    {
        Qt::Edges edges;
        if (!SkinFrame::of(dialog)->sizable || dialog->minimumSize() == dialog->maximumSize())
            return edges;
        edges.setFlag(Qt::LeftEdge, at.x() < resizeBorder);
        edges.setFlag(Qt::RightEdge, at.x() >= dialog->width() - resizeBorder);
        edges.setFlag(Qt::TopEdge, at.y() < resizeBorder);
        edges.setFlag(Qt::BottomEdge, at.y() >= dialog->height() - resizeBorder);
        return edges;
    }
    static void setEdges(QDialog* dialog, Qt::Edges edges)
    {
        auto* frame = SkinFrame::of(dialog);
        if (frame->edges == edges)
            return;
        frame->edges = edges;
        const bool left = edges.testFlag(Qt::LeftEdge), right = edges.testFlag(Qt::RightEdge), top = edges.testFlag(Qt::TopEdge),
                   bottom = edges.testFlag(Qt::BottomEdge);
        if (!edges)
            dialog->unsetCursor();
        else if ((left && top) || (right && bottom))
            dialog->setCursor(Qt::SizeFDiagCursor);
        else if ((right && top) || (left && bottom))
            dialog->setCursor(Qt::SizeBDiagCursor);
        else
            dialog->setCursor(left || right ? Qt::SizeHorCursor : Qt::SizeVerCursor);
    }

    void modalGone(QObject* dialog)
    {
        if (!m_modal.remove(dialog))
            return;
        disconnect(dialog, &QObject::destroyed, this, &SkinFilter::modalGone);
        notify();
    }
    void notify()
    {
        const bool open = !m_modal.isEmpty();
        if (open == m_wasOpen)
            return;
        m_wasOpen = open;
        if (modalChanged)
            modalChanged(open);
    }

    QSet<QObject*> m_modal;
    bool m_wasOpen = false;
};

// The launcher's flat fills (buttonFill, fieldFill and popupSurface in Main.qml).
QString buildSheet()
{
    const bool dark = look.dark;
    const QString symbols = QStringLiteral(":/qt/qml/ProjectGlass/assets/symbols/");
    QString css = QStringLiteral(R"(
QWidget { color: %ink%; font-family: %font%; font-size: 13px; selection-background-color: %accent%; selection-color: %onAccent%; }
QDialog { background: transparent; }
QMainWindow { background: %bg%; }
QDialog QMainWindow, QToolBar { background: transparent; border: none; }
QLabel, QCheckBox, QRadioButton { background: transparent; }
QAbstractScrollArea, QScrollArea > QWidget > QWidget { background: transparent; border: none; }
QGroupBox { background: %plate%; border: none; border-radius: 14px; margin-top: 26px; padding: 14px 12px 10px 12px; font-weight: 600; }
QGroupBox[title=""] { margin-top: 0; }
QGroupBox::title { subcontrol-origin: margin; subcontrol-position: top left; left: 8px; top: 2px; color: %muted%; background: transparent; }
QGroupBox > QLabel, QGroupBox > QCheckBox, QGroupBox > QRadioButton { font-weight: normal; }
QPushButton { background: %button%; border: none; border-radius: 17px; padding: 0 14px; min-height: 34px; min-width: 52px; font-weight: normal; }
QPushButton:hover { background: %buttonHover%; }
QPushButton:pressed, QPushButton:checked { background: %buttonDown%; }
QPushButton:disabled { color: %faint%; }
QPushButton:default, QPushButton[primary="true"] { background: %accent%; color: %onAccent%; }
QPushButton:default:pressed, QPushButton[primary="true"]:pressed { background: %accentDown%; }
QPushButton:default:hover:!pressed, QPushButton[primary="true"]:hover:!pressed { background: %accentHover%; }
QPushButton:default:disabled, QPushButton[primary="true"]:disabled { background: %button%; color: %faint%; }
QPushButton::menu-indicator { image: none; }
QDialogButtonBox { button-layout: 1; dialogbuttonbox-buttons-have-icons: 0; }
)");
    css += QStringLiteral(R"(
QLineEdit, QAbstractSpinBox, QComboBox, QPlainTextEdit, QTextEdit { background: %field%; border: 1px solid %rim%; border-radius: 10px; padding: 5px 10px; font-weight: normal; }
QLineEdit, QAbstractSpinBox, QComboBox { min-height: 22px; }
QLineEdit:focus, QAbstractSpinBox:focus, QComboBox:focus, QPlainTextEdit:focus, QTextEdit:focus { border-color: %accent%; }
QTextEdit[readOnly="true"]:focus, QPlainTextEdit[readOnly="true"]:focus { border-color: %rim%; }
QAbstractSpinBox QLineEdit, QComboBox QLineEdit { background: transparent; border: none; padding: 0 8px; min-height: 0; }
QAbstractSpinBox::up-button, QAbstractSpinBox::down-button { width: 0; border: none; }
QComboBox::drop-down { border: none; width: 26px; }
QComboBox::down-arrow { image: url(%arrow%); width: 12px; height: 12px; }
QComboBox QAbstractItemView { background: %menu%; border: 1px solid %rim%; border-radius: 10px; padding: 4px; outline: 0; selection-background-color: %accent%; }
QCheckBox { spacing: 8px; font-weight: normal; }
QCheckBox::indicator, QGroupBox::indicator, QAbstractItemView::indicator { width: 18px; height: 18px; border-radius: 6px; border: 1px solid %edge%; background: %rail%; }
QCheckBox::indicator:checked, QCheckBox::indicator:indeterminate, QGroupBox::indicator:checked, QAbstractItemView::indicator:checked, QAbstractItemView::indicator:indeterminate { width: 20px; height: 20px; border: none; background: %accent%; image: url(%check%); }
QCheckBox::indicator:indeterminate, QAbstractItemView::indicator:indeterminate { image: url(%dash%); }
QCheckBox::indicator:checked:disabled, QCheckBox::indicator:indeterminate:disabled, QRadioButton::indicator:checked:disabled { background: %accentFaint%; }
QCheckBox:disabled, QRadioButton:disabled { color: %faint%; }
QRadioButton { spacing: 8px; font-weight: normal; }
QRadioButton::indicator { width: 18px; height: 18px; border-radius: 10px; border: 1px solid %edge%; background: %rail%; }
QRadioButton::indicator:checked { width: 20px; height: 20px; border: none; background: %accent%; image: url(%dot%); }
QProgressBar { background: transparent; border: none; min-height: 18px; max-height: 18px; }
QListView, QTreeView, QTableView { background: %plate%; border: none; border-radius: 14px; padding: 6px; outline: 0; alternate-background-color: transparent; }
QListView::item, QTreeView::item { border-radius: 8px; padding: 5px 8px; }
QListView::item:hover:!selected, QTreeView::item:hover:!selected { background: %button%; }
QListView::item:selected, QTreeView::item:selected { background: %accent%; color: %onAccent%; }
QHeaderView, QHeaderView::section { background: transparent; border: none; }
QHeaderView::section { border-bottom: 1px solid %rim%; padding: 4px 6px; color: %muted%; }
QTabWidget::pane { border: none; background: transparent; }
QTabBar::tab { background: %button%; border-radius: 13px; padding: 5px 14px; margin: 2px 4px 2px 0; }
QTabBar::tab:selected { background: %accent%; color: %onAccent%; }
)");
    css += QStringLiteral(R"(
QSlider:horizontal { min-height: 24px; }
QSlider::groove:horizontal { height: 6px; background: %line%; border-radius: 3px; }
QSlider::sub-page:horizontal { background: %accent%; border-radius: 3px; }
QSlider::handle:horizontal { background: %knob%; border: 1px solid %edge%; width: 18px; height: 18px; margin: -7px 0; border-radius: 10px; }
QScrollBar:vertical { background: transparent; width: 10px; margin: 2px; }
QScrollBar:horizontal { background: transparent; height: 10px; margin: 2px; }
QScrollBar::handle { background: %line%; border-radius: 3px; min-height: 30px; min-width: 30px; }
QScrollBar::add-line, QScrollBar::sub-line { width: 0; height: 0; }
QScrollBar::add-page, QScrollBar::sub-page { background: transparent; }
QMenu { background: %menu%; border: 1px solid %rim%; border-radius: 10px; padding: 5px; }
QMenu::item { padding: 5px 20px 5px 24px; border-radius: 6px; }
QMenu::item:selected { background: %accent%; color: %onAccent%; }
QMenu::separator { height: 1px; background: %rim%; margin: 5px 10px; }
QToolButton { background: transparent; border: none; border-radius: 8px; padding: 4px; }
QToolButton:hover { background: %button%; }
QToolBar { spacing: 4px; padding: 0; }
QToolBar::separator { background: transparent; width: 6px; height: 6px; }
WideBar QToolButton, QToolButton#launchButton { background: %button%; border-radius: 17px; padding: 0 14px; min-height: 34px; }
WideBar QToolButton:hover, QToolButton#launchButton:hover { background: %buttonHover%; }
QToolButton#launchButton:pressed, WideBar QToolButton:pressed, WideBar QToolButton:checked { background: %buttonDown%; }
WideBar QToolButton:disabled, QToolButton#launchButton:disabled { color: %faint%; background: %plate%; }
WideBar QToolButton { border-radius: 14px; min-height: 28px; }
WideBar QToolButton[popupMode="1"] { padding: 0 26px; }
QToolButton#launchButton { padding: 0 32px 0 18px; }
WideBar QToolButton::menu-button, QToolButton#launchButton::menu-button { background: transparent; border: none; width: 26px; }
WideBar QToolButton::menu-arrow, QToolButton#launchButton::menu-arrow { image: url(%arrow%); width: 12px; height: 12px; }
QToolTip { background: %menu%; color: %ink%; border: 1px solid %line%; border-radius: 6px; padding: 4px 8px; }
QMessageBox QLabel#qt_msgbox_informativelabel { color: %muted%; }
)");
    // Message boxes and lists have system fonts of their own, without the Chinese face.
    QStringList fonts;
    for (const auto& family : QApplication::font().families())
        fonts << '"' + family + '"';
    const QString glyph = onAccent() == QColor(Qt::white) ? ".white.svg" : ".svg";
    const auto mixed = [](double part, int with) {
        const auto channel = [&](int own) { return static_cast<int>(std::lround(own * (1 - part) + with * part)); };
        return QColor(channel(look.accent.red()), channel(look.accent.green()), channel(look.accent.blue()));
    };
    const QList<QPair<QString, QString>> tokens{
        { "%font%", fonts.join(", ") },
        { "%bg%", dark ? "#1C1C1E" : "#F2F2F7" },
        { "%menu%", dark ? "#363638" : "#FFFFFF" },
        { "%plate%", dark ? "rgba(255,255,255,14)" : "rgba(0,0,0,10)" },
        { "%field%", dark ? "rgba(255,255,255,20)" : "rgba(255,255,255,170)" },
        { "%ink%", dark ? "#F5F5F7" : "#1D1D1F" },
        { "%muted%", dark ? "#AAB8CC" : "#58697D" },
        { "%faint%", dark ? "rgba(245,245,247,110)" : "rgba(29,29,31,110)" },
        { "%rim%", dark ? "rgba(255,255,255,20)" : "rgba(0,0,0,26)" },
        { "%line%", dark ? "rgba(255,255,255,50)" : "rgba(0,0,0,50)" },
        { "%knob%", dark ? "#FFFFFF" : "#EBEBEB" },  // light: HDR screens glare on white
        { "%edge%", dark ? "rgba(255,255,255,20)" : "rgba(0,0,0,20)" },
        { "%rail%", dark ? "rgba(255,255,255,26)" : "rgba(0,0,0,26)" },
        // As buttonFill and primaryFill in Main.qml.
        { "%buttonHover%", dark ? "rgba(255,255,255,61)" : "rgba(0,0,0,43)" },
        { "%buttonDown%", dark ? "rgba(255,255,255,77)" : "rgba(0,0,0,61)" },
        { "%button%", dark ? "rgba(255,255,255,38)" : "rgba(0,0,0,26)" },
        { "%accentHover%", mixed(0.12, 255).name() },
        { "%accentDown%", mixed(0.15, 0).name() },
        { "%accentFaint%", QString("rgba(%1,%2,%3,102)").arg(look.accent.red()).arg(look.accent.green()).arg(look.accent.blue()) },
        { "%accent%", look.accent.name() },
        { "%onAccent%", onAccent().name() },
        { "%arrow%", symbols + (dark ? "chevron.up.chevron.down.white.svg" : "chevron.up.chevron.down.svg") },
        { "%check%", symbols + "control.check" + glyph },
        { "%dash%", symbols + "control.dash" + glyph },
        { "%dot%", symbols + "control.dot" + glyph },
    };
    for (const auto& token : tokens)
        css.replace(token.first, token.second);
    return css;
}

}  // namespace

namespace LauncherSkin {

// The settings are named in full: the updater has another application name.
void install()
{
    const QSettings settings(BuildConfig.LAUNCHER_NAME, BuildConfig.LAUNCHER_NAME);
    if (const QColor accent(settings.value("DialogSkin/accent").toString()); accent.isValid())
        look.accent = accent;
    look.dark = settings.value("DialogSkin/dark", true).toBool();
    sheet = buildSheet();
    qApp->installEventFilter(new SkinFilter(qApp));
    restore();
}

namespace {

void saveLook()
{
    QSettings settings(BuildConfig.LAUNCHER_NAME, BuildConfig.LAUNCHER_NAME);
    settings.setValue("DialogSkin/accent", look.accent.name());
    settings.setValue("DialogSkin/dark", look.dark);
}

void applyLook(const Look& wanted)
{
    // The sheet's text holds all that can differ: accent, appearance and the fonts,
    // which Frontend.cpp sets after install().
    static bool applied = false;
    look = wanted;
    const QString next = buildSheet();
    if (applied && next == sheet)
        return;
    applied = true;
    sheet = next;
    // Prism's plain icons come in black and in white.
    if (const auto icons = QIcon::themeName(); icons == "flat" || icons == "flat_white")
        QIcon::setThemeName(look.dark ? "flat_white" : "flat");
    auto palette = qApp->palette();
    palette.setColor(QPalette::Link, look.accent);
    palette.setColor(QPalette::HighlightedText, onAccent());  // icons of selected rows (HintOverrideProxyStyle)
    qApp->setPalette(palette);
    restore();
}

}  // namespace

void setLook(const QString& accent, bool dark)
{
    // While Main.qml loads, both pass through their defaults, and the colour
    // picker changes the accent with every step: the sheet is built once they
    // settle, and saved once they rest.
    static Look wanted;
    static QTimer *apply = nullptr, *save = nullptr;
    if (!apply) {
        wanted = look;
        apply = new QTimer(qApp);
        apply->setSingleShot(true);
        save = new QTimer(qApp);
        save->setSingleShot(true);
        QObject::connect(apply, &QTimer::timeout, qApp, [] {
            const Look before = look;
            applyLook(wanted);
            if (look.accent != before.accent || look.dark != before.dark)
                save->start(500);
        });
        QObject::connect(save, &QTimer::timeout, qApp, saveLook);
        QObject::connect(qApp, &QCoreApplication::aboutToQuit, qApp, [] {
            if (save->isActive())
                saveLook();
        });
    }
    if (const QColor color(accent); color.isValid())
        wanted.accent = color;
    wanted.dark = dark;
    apply->start(50);
}

void restore()
{
    if (!sheet.isEmpty() && qApp->styleSheet() != sheet)
        qApp->setStyleSheet(sheet);
}

void setHost(QWindow* window)
{
    host = window;
}

void setModalChanged(std::function<void(bool)> callback)
{
    modalChanged = std::move(callback);
}

Progress::Progress(const QString& text, int maximum, QWidget* parent) : QDialog(parent), m_bar(new QProgressBar(this))
{
    setWindowTitle(text);
    setMinimumWidth(420);
    auto* column = new QVBoxLayout(this);
    m_bar->setRange(0, maximum);
    column->addWidget(m_bar);
}

void Progress::setValue(int value)
{
    m_bar->setValue(value);
    if (m_bar->maximum() > 0 && value >= m_bar->maximum())
        hide();
}

void Progress::setMaximum(int maximum)
{
    m_bar->setMaximum(maximum);
}

}  // namespace LauncherSkin
