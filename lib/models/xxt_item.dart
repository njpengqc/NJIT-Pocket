enum XxtKind {
  homework('作业'),
  exam('考试'),
  notice('通知');

  const XxtKind(this.label);

  final String label;

  static XxtKind fromName(String? name) {
    for (final XxtKind kind in XxtKind.values) {
      if (kind.name == name) return kind;
    }
    return XxtKind.notice;
  }
}

/// 作业 / 考试 / 通知统一条目。
class XxtItem {
  const XxtItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.content,
    required this.source,
    required this.publishText,
    this.deadline,
    this.isRead = false,
  });

  final String id;
  final XxtKind kind;
  final String title;
  final String content;

  /// 课程名 / 发送人。
  final String source;
  final String publishText;
  final DateTime? deadline;
  final bool isRead;

  bool get urgent {
    final DateTime? due = deadline;
    if (due == null) return false;
    final Duration left = due.difference(DateTime.now());
    return !left.isNegative && left <= const Duration(hours: 24);
  }

  bool get expired {
    final DateTime? due = deadline;
    return due != null && due.isBefore(DateTime.now());
  }

  String get deadlineText {
    final DateTime? due = deadline;
    if (due == null) return '截止时间未知';
    final Duration left = due.difference(DateTime.now());
    if (left.isNegative) return '已截止';
    if (left.inDays >= 1) {
      return '剩余 ${left.inDays} 天 ${left.inHours % 24} 小时';
    }
    if (left.inHours >= 1) {
      return '剩余 ${left.inHours} 小时 ${left.inMinutes % 60} 分';
    }
    return '剩余 ${left.inMinutes} 分钟';
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'kind': kind.name,
        'title': title,
        'content': content,
        'source': source,
        'publish': publishText,
        'deadline': deadline?.toIso8601String(),
        'read': isRead,
      };

  factory XxtItem.fromJson(Map<String, dynamic> json) {
    final String? deadlineRaw = json['deadline']?.toString();
    return XxtItem(
      id: (json['id'] ?? '').toString(),
      kind: XxtKind.fromName(json['kind']?.toString()),
      title: (json['title'] ?? '').toString(),
      content: (json['content'] ?? '').toString(),
      source: (json['source'] ?? '').toString(),
      publishText: (json['publish'] ?? '').toString(),
      deadline: deadlineRaw == null ? null : DateTime.tryParse(deadlineRaw),
      isRead: json['read'] == true,
    );
  }
}
