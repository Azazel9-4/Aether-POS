import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:equatable/equatable.dart';
import 'branding_state.dart';

abstract class BrandingEvent extends Equatable {
  const BrandingEvent();
  @override
  List<Object?> get props => [];
}

class UpdateBusinessName extends BrandingEvent {
  final String name;
  const UpdateBusinessName(this.name);
  @override
  List<Object?> get props => [name];
}

class UpdateFont extends BrandingEvent {
  final String font;
  const UpdateFont(this.font);
  @override
  List<Object?> get props => [font];
}

class UpdateFontColor extends BrandingEvent {
  final Color color;
  const UpdateFontColor(this.color);
  @override
  List<Object?> get props => [color.value];
}

class UpdatePalette extends BrandingEvent {
  final BrandPalette palette;
  const UpdatePalette(this.palette);
  @override
  List<Object?> get props => [palette];
}

class ToggleDarkMode extends BrandingEvent {
  final bool value;
  const ToggleDarkMode(this.value);
  @override
  List<Object?> get props => [value];
}

class UpdateLogo extends BrandingEvent {
  final Uint8List bytes;
  const UpdateLogo(this.bytes);
  @override
  List<Object?> get props => [bytes];
}

class RemoveLogo extends BrandingEvent {
  const RemoveLogo();
}

class AddCustomPalette extends BrandingEvent {
  final BrandPalette palette;
  const AddCustomPalette(this.palette);
  @override
  List<Object?> get props => [palette];
}

class UpdateCustomPalette extends BrandingEvent {
  final BrandPalette palette;
  const UpdateCustomPalette(this.palette);
  @override
  List<Object?> get props => [palette];
}

class DeleteCustomPalette extends BrandingEvent {
  final String paletteId;
  const DeleteCustomPalette(this.paletteId);
  @override
  List<Object?> get props => [paletteId];
}

class LoadBranding extends BrandingEvent {
  const LoadBranding();
}