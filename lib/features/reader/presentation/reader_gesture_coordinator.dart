class ReaderGestureCoordinator {
  bool _bottomSheetOpen = false;

  void onBottomSheetOpened() => _bottomSheetOpen = true;
  void onBottomSheetClosed() => _bottomSheetOpen = false;

  bool get canInteract => !_bottomSheetOpen;
}
