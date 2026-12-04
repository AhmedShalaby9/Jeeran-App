import 'package:equatable/equatable.dart';
import '../../domain/entities/property_filter_params.dart';

abstract class PropertiesEvent extends Equatable {
  const PropertiesEvent();
  @override
  List<Object?> get props => [];
}

class FetchPropertiesEvent extends PropertiesEvent {
  final PropertyFilterParams params;

  /// Refetches even if these are the same params already loaded — used after an edit,
  /// approval or other change that the cached list wouldn't otherwise know to reflect.
  final bool force;

  const FetchPropertiesEvent(this.params, {this.force = false});

  @override
  List<Object?> get props => [params, force];
}

class LoadMorePropertiesEvent extends PropertiesEvent {
  const LoadMorePropertiesEvent();
}

class ResetFiltersEvent extends PropertiesEvent {
  const ResetFiltersEvent();
}

class ApprovePropertyEvent extends PropertiesEvent {
  final int id;
  const ApprovePropertyEvent(this.id);
  @override
  List<Object?> get props => [id];
}

class RejectPropertyEvent extends PropertiesEvent {
  final int id;
  final String rejectionReason;
  const RejectPropertyEvent(this.id, this.rejectionReason);
  @override
  List<Object?> get props => [id, rejectionReason];
}
