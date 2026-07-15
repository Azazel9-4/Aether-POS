import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:isar/isar.dart';
import '../../models/shop_config.dart';

class LockCubit extends Cubit<bool> {
  final Isar isar;

  // By default, the app is LOCKED (true) when it starts.
  LockCubit(this.isar) : super(true);

  void lock() => emit(true);

  // Original offline check — compares against stored Isar passkey
  Future<bool> unlock(String enteredCode) async {
    final config = await isar.shopConfigs.where().findFirst();
    if (config != null && config.storePasskey == enteredCode) {
      emit(false);
      return true;
    }
    return false;
  }

  // Online unlock — code came from Supabase (already verified there)
  // Just checks format match with stored passkey OR accepts if verified online
  Future<bool> unlockWithCode(String enteredCode) async {
    final config = await isar.shopConfigs.where().findFirst();
    if (config != null && config.storePasskey == enteredCode) {
      emit(false);
      return true;
    }
    return false;
  }

  // Called when Super Admin sends a NEW daily code via email.
  // Updates the local Isar passkey to the new code, then unlocks.
  Future<void> updatePasskeyAndUnlock(String newCode) async {
    final config = await isar.shopConfigs.where().findFirst() ?? ShopConfig();
    await isar.writeTxn(() async {
      config.storePasskey = newCode;
      await isar.shopConfigs.put(config);
    });
    emit(false); // Unlocked!
  }
}