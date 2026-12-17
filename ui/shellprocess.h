#pragma once
#include <QObject>
#include <QProcess>
#include <QtQml/qqmlregistration.h>

// Line-based shell for the Terminal app when qmltermwidget is not installed:
// a bash child on pipes (no pty), so full-screen programs like vim will not
// work, but ordinary commands, pipes and cd do. Output is plain text with
// ANSI escapes stripped.
class ShellProcess : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QString cwd READ cwd NOTIFY cwdChanged)
    Q_PROPERTY(bool running READ running NOTIFY runningChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
public:
    explicit ShellProcess(QObject *parent = nullptr);
    ~ShellProcess() override;
    QString cwd() const { return m_cwd; }
    bool running() const { return m_process.state() != QProcess::NotRunning; }
    bool busy() const { return m_busy; }
    Q_INVOKABLE void start();
    Q_INVOKABLE void run(const QString &command);
    Q_INVOKABLE void interrupt();
    Q_INVOKABLE void stop();
signals:
    void output(const QString &text);
    void finished();
    void cwdChanged();
    void runningChanged();
    void busyChanged();
private:
    void readOutput();
    void setBusy(bool busy);
    QProcess m_process;
    QByteArray m_pending;
    QString m_cwd;
    bool m_busy = false;
};
