class Exam {
  final String id;
  final String? subjectId;
  final String subject;
  final String date; // yyyy-MM-dd
  final String? time; // HH:mm
  final String? room;

  const Exam({
    required this.id,
    this.subjectId,
    required this.subject,
    required this.date,
    this.time,
    this.room,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'subjectId': subjectId,
    'subject': subject,
    'date': date,
    if (time != null && time!.isNotEmpty) 'time': time,
    if (room != null && room!.isNotEmpty) 'room': room,
  };

  factory Exam.fromMap(Map<String, dynamic> map) => Exam(
    id: map['id'] as String,
    subjectId: map['subjectId'] as String?,
    subject: map['subject'] as String,
    date: map['date'] as String,
    time: map['time'] as String?,
    room: map['room'] as String?,
  );
}
