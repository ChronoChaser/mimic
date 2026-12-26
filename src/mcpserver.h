#pragma once

#include <QtQml/qqmlregistration.h>

#include <QHttpServerResponder>
#include <QJsonObject>
#include <map>
#include <QObject>
#include <QVariantList>
#include <QVariantMap>

class QHttpServer;
class QHttpServerRequest;
class QHttpServerResponse;
class QTcpServer;

// MCP Streamable HTTP endpoint for Mimic.
//
// The server owns only the JSON-RPC/MCP envelope and transport. Every tool
// definition and tool implementation lives in QML. A tools/call request is
// handed to QML synchronously through toolCallRequested(); QML must answer by
// invoking replyToolCall() before the signal returns.
class McpServer : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(bool running READ isRunning NOTIFY runningChanged FINAL)
    Q_PROPERTY(int port READ port NOTIFY runningChanged FINAL)
    Q_PROPERTY(QString endpoint READ endpoint NOTIFY runningChanged FINAL)
    Q_PROPERTY(QString errorString READ errorString NOTIFY runningChanged FINAL)
    Q_PROPERTY(QVariantList toolDefinitions READ toolDefinitions
                       WRITE setToolDefinitions NOTIFY toolDefinitionsChanged FINAL)
    Q_PROPERTY(int requestCount READ requestCount NOTIFY requestCountChanged FINAL)
    Q_PROPERTY(QString lastToolName READ lastToolName NOTIFY activityChanged FINAL)

public:
    explicit McpServer(QObject *parent = nullptr);
    ~McpServer() override;

    bool isRunning() const { return m_running; }
    int port() const { return m_port; }
    QString endpoint() const;
    QString errorString() const { return m_errorString; }
    QVariantList toolDefinitions() const { return m_toolDefinitions; }
    void setToolDefinitions(const QVariantList &definitions);
    int requestCount() const { return m_requestCount; }
    QString lastToolName() const { return m_lastToolName; }

    Q_INVOKABLE bool start(int port = 6712);
    Q_INVOKABLE void stop();

    // Called by the QML dispatcher when a tool finishes. `result` should be a
    // complete MCP CallToolResult object ({content: [...], isError?, ...}).
    Q_INVOKABLE void replyToolCall(const QString &callId, const QVariantMap &result);

Q_SIGNALS:
    void toolCallRequested(const QString &callId,
                           const QString &toolName,
                           const QVariantMap &arguments);
    void runningChanged();
    void toolDefinitionsChanged();
    void requestCountChanged();
    void activityChanged();

private:
    void handlePost(const QHttpServerRequest &request, QHttpServerResponder &&responder);
    QHttpServerResponse handleGet();
    QJsonObject handleRpc(const QJsonObject &request, int &httpStatus, QHttpServerResponder &responder);
    QJsonObject makeError(const QJsonValue &id, int code, const QString &message,
                          const QJsonValue &data = {}) const;
    QJsonObject makeToolListResult() const;
    void setRunning(bool running, const QString &error = {});
    void bumpRequest();

    QHttpServer *m_httpServer = nullptr;
    QTcpServer *m_tcpServer = nullptr;
    QVariantList m_toolDefinitions;
    bool m_running = false;
    int m_port = 0;
    QString m_errorString;
    int m_requestCount = 0;
    QString m_lastToolName;

    struct PendingCall {
        QHttpServerResponder responder;
        QJsonValue rpcId;
    };
    std::map<QString, PendingCall> m_calls;
};
