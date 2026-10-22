enum StoreChangeDomain { library, settings, timetable, exams, generation }

class StoreChange {
  final StoreChangeDomain domain;
  final int revision;
  final String generation;
  const StoreChange(this.domain, this.revision, this.generation);
}
