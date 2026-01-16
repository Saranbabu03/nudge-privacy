class Reminder {
  final int? id;
  final String? contactName;
  final String? phoneNumber;
  final String taskDescription;
  final int timestamp;
  final bool isDone;

  Reminder({
    this.id,
    this.contactName,
    this.phoneNumber,
    required this.taskDescription,
    required this.timestamp,
    this.isDone = false,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'contactName': contactName,
      'phoneNumber': phoneNumber,
      'taskDescription': taskDescription,
      'timestamp': timestamp,
      'isDone': isDone ? 1 : 0,
    };
  }

  factory Reminder.fromMap(Map<String, dynamic> map) {
    return Reminder(
      id: map['id'],
      contactName: map['contactName'],
      phoneNumber: map['phoneNumber'],
      taskDescription: map['taskDescription'],
      timestamp: map['timestamp'],
      isDone: map['isDone'] == 1,
    );
  }

  Reminder copyWith({
    int? id,
    String? contactName,
    String? phoneNumber,
    String? taskDescription,
    int? timestamp,
    bool? isDone,
  }) {
    return Reminder(
      id: id ?? this.id,
      contactName: contactName ?? this.contactName,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      taskDescription: taskDescription ?? this.taskDescription,
      timestamp: timestamp ?? this.timestamp,
      isDone: isDone ?? this.isDone,
    );
  }
}
