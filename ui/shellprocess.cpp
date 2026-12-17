#include "shellprocess.h"
#include <QDir>
#include <QFile>
#include <QRegularExpression>
#ifdef Q_OS_LINUX
#include <csignal>
#include <sys/types.h>
#endif

namespace {
constexpr char Marker = '\x1e'; // record separator: ends each command's output, followed by $PWD

QString displayPath(const QString &path)
{
    const QString home = QDir::homePath();
    if (path == home) return QStringLiteral("~");
    if (path.startsWith(home + '/')) return '~' + path.mid(home.size());
    return path;
}
}

ShellProcess::ShellProcess(QObject *parent) : QObject(parent)
{
    m_process.setProcessChannelMode(QProcess::MergedChannels);
    m_process.setWorkingDirectory(QDir::homePath());
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    env.insert("TERM", "dumb");
    env.insert("PAGER", "cat");
    env.insert("GIT_PAGER", "cat");
    env.insert("NO_COLOR", "1");
    m_process.setProcessEnvironment(env);
    m_cwd = displayPath(QDir::homePath());
    connect(&m_process, &QProcess::readyRead, this, &ShellProcess::readOutput);
    connect(&m_process, &QProcess::stateChanged, this, &ShellProcess::runningChanged);
    connect(&m_process, &QProcess::finished, this, [this] {
        readOutput();
        setBusy(false);
        emit finished();
    });
}

ShellProcess::~ShellProcess() { stop(); }

void ShellProcess::start()
{
    if (running()) return;
    // stdin is a pipe, so bash reads commands from it without job control or a prompt.
    m_process.start("/bin/bash", {"--noprofile", "--norc", "-s"});
}

void ShellProcess::run(const QString &command)
{
    if (!running()) start();
    if (!m_process.waitForStarted(2000)) {
        emit output(QStringLiteral("Could not start /bin/bash\n"));
        return;
    }
    setBusy(true);
    // stdin goes to /dev/null so programs that read input end instead of hanging.
    QByteArray line = command.toUtf8();
    line += "\n} </dev/null; printf '\\036%s\\n' \"$PWD\"\n";
    m_process.write("{ " + line);
}

void ShellProcess::interrupt()
{
#ifdef Q_OS_LINUX
    if (!running()) return;
    // SIGINT every child of bash (its running command), leaving bash alive.
    const qint64 pid = m_process.processId();
    QFile children(QStringLiteral("/proc/%1/task/%1/children").arg(pid));
    if (!children.open(QIODevice::ReadOnly)) return;
    for (const QByteArray &child : children.readAll().split(' ')) {
        bool ok = false;
        const pid_t id = child.trimmed().toInt(&ok);
        if (ok && id > 0) ::kill(id, SIGINT);
    }
#endif
}

void ShellProcess::stop()
{
    if (!running()) return;
    m_process.closeWriteChannel();
    m_process.terminate();
    if (!m_process.waitForFinished(500)) m_process.kill();
}

void ShellProcess::readOutput()
{
    static const QRegularExpression ansi(QStringLiteral("\x1b\\[[0-9;?]*[ -/]*[@-~]|\x1b\\][^\x07]*\x07|\x1b[()][A-Za-z0-9]|\r"));
    m_pending += m_process.readAll();
    QString text;
    for (;;) {
        const int mark = m_pending.indexOf(Marker);
        if (mark < 0) break;
        const int end = m_pending.indexOf('\n', mark);
        if (end < 0) break; // wait for the rest of the $PWD line
        text += QString::fromUtf8(m_pending.left(mark));
        const QString dir = displayPath(QString::fromUtf8(m_pending.mid(mark + 1, end - mark - 1)));
        m_pending.remove(0, end + 1);
        if (dir != m_cwd) { m_cwd = dir; emit cwdChanged(); }
        setBusy(false);
    }
    // Flush plain output now, keeping any incomplete UTF-8 tail or marker for later.
    if (m_pending.indexOf(Marker) < 0) {
        int keep = 0;
        for (int i = m_pending.size() - 1; i >= 0 && i >= m_pending.size() - 4; --i) {
            const uchar c = uchar(m_pending.at(i));
            if ((c & 0xC0) == 0x80) continue;            // continuation byte
            const int need = c >= 0xF0 ? 4 : c >= 0xE0 ? 3 : c >= 0xC0 ? 2 : 1;
            if (m_pending.size() - i < need) keep = m_pending.size() - i;
            break;
        }
        text += QString::fromUtf8(m_pending.left(m_pending.size() - keep));
        m_pending.remove(0, m_pending.size() - keep);
    }
    text.remove(ansi);
    if (!text.isEmpty()) emit output(text);
}

void ShellProcess::setBusy(bool busy)
{
    if (m_busy == busy) return;
    m_busy = busy;
    emit busyChanged();
}
