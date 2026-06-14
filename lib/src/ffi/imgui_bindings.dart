import 'dart:ffi' as ffi;
import 'package:ffi/ffi.dart';

// ignore_for_file: camel_case_types, non_constant_identifier_names, library_private_types_in_public_api

// ---------------------------------------------------------------------------
// Native function typedefs
// ---------------------------------------------------------------------------

typedef _WantInt_C  = ffi.Int32 Function();
typedef _WantInt_D  = int     Function();

typedef _BeginC = ffi.Int32 Function(
    ffi.Pointer<Utf8> name, ffi.Pointer<ffi.Int32> open, ffi.Int32 flags);
typedef _BeginD = int Function(
    ffi.Pointer<Utf8> name, ffi.Pointer<ffi.Int32> open, int flags);

typedef _VoidC = ffi.Void Function();
typedef _VoidD = void Function();

typedef _TextC = ffi.Void Function(ffi.Pointer<Utf8> text);
typedef _TextD = void Function(ffi.Pointer<Utf8> text);

typedef _TextColoredC = ffi.Void Function(
    ffi.Float r, ffi.Float g, ffi.Float b, ffi.Float a, ffi.Pointer<Utf8> t);
typedef _TextColoredD = void Function(
    double r, double g, double b, double a, ffi.Pointer<Utf8> t);

typedef _SameLineC = ffi.Void Function(ffi.Float ox, ffi.Float sp);
typedef _SameLineD = void Function(double ox, double sp);

typedef _DummyC = ffi.Void Function(ffi.Float w, ffi.Float h);
typedef _DummyD = void Function(double w, double h);

typedef _ButtonC = ffi.Int32 Function(
    ffi.Pointer<Utf8> lbl, ffi.Float w, ffi.Float h);
typedef _ButtonD = int Function(ffi.Pointer<Utf8> lbl, double w, double h);

typedef _SmallButtonC = ffi.Int32 Function(ffi.Pointer<Utf8> lbl);
typedef _SmallButtonD = int      Function(ffi.Pointer<Utf8> lbl);

typedef _SelectableC = ffi.Int32 Function(
    ffi.Pointer<Utf8> lbl, ffi.Int32 sel, ffi.Int32 flags,
    ffi.Float w, ffi.Float h);
typedef _SelectableD = int Function(
    ffi.Pointer<Utf8> lbl, int sel, int flags, double w, double h);

typedef _CheckboxC = ffi.Int32 Function(
    ffi.Pointer<Utf8> lbl, ffi.Pointer<ffi.Int32> v);
typedef _CheckboxD = int Function(
    ffi.Pointer<Utf8> lbl, ffi.Pointer<ffi.Int32> v);

typedef _DragFloat3C = ffi.Int32 Function(
    ffi.Pointer<Utf8> lbl, ffi.Pointer<ffi.Float> xyz,
    ffi.Float speed, ffi.Float vmin, ffi.Float vmax);
typedef _DragFloat3D = int Function(
    ffi.Pointer<Utf8> lbl, ffi.Pointer<ffi.Float> xyz,
    double speed, double vmin, double vmax);

typedef _ColorEdit4C = ffi.Int32 Function(
    ffi.Pointer<Utf8> lbl, ffi.Pointer<ffi.Float> rgba, ffi.Int32 flags);
typedef _ColorEdit4D = int Function(
    ffi.Pointer<Utf8> lbl, ffi.Pointer<ffi.Float> rgba, int flags);

typedef _InputTextC = ffi.Int32 Function(
    ffi.Pointer<Utf8> lbl, ffi.Pointer<Utf8> buf,
    ffi.Int32 sz, ffi.Int32 flags);
typedef _InputTextD = int Function(
    ffi.Pointer<Utf8> lbl, ffi.Pointer<Utf8> buf, int sz, int flags);

typedef _PushColorC = ffi.Void Function(
    ffi.Int32 idx, ffi.Float r, ffi.Float g, ffi.Float b, ffi.Float a);
typedef _PushColorD = void Function(
    int idx, double r, double g, double b, double a);

typedef _PopColorC = ffi.Void Function(ffi.Int32 n);
typedef _PopColorD = void Function(int n);

typedef _PushItemWidthC = ffi.Void Function(ffi.Float w);
typedef _PushItemWidthD = void Function(double w);

typedef _SetNextWinPosC = ffi.Void Function(
    ffi.Float x, ffi.Float y, ffi.Int32 cond);
typedef _SetNextWinPosD = void Function(double x, double y, int cond);

typedef _SetNextWinSizeC = ffi.Void Function(
    ffi.Float w, ffi.Float h, ffi.Int32 cond);
typedef _SetNextWinSizeD = void Function(double w, double h, int cond);

typedef _AlphaC = ffi.Void Function(ffi.Float a);
typedef _AlphaD = void Function(double a);

// ImGuizmo
typedef _GuizmoRectC = ffi.Void Function(
    ffi.Float x, ffi.Float y, ffi.Float w, ffi.Float h);
typedef _GuizmoRectD = void Function(double x, double y, double w, double h);

typedef _ManipulateC = ffi.Int32 Function(
    ffi.Pointer<ffi.Float> view, ffi.Pointer<ffi.Float> proj,
    ffi.Int32 op, ffi.Int32 mode, ffi.Pointer<ffi.Float> matrix);
typedef _ManipulateD = int Function(
    ffi.Pointer<ffi.Float> view, ffi.Pointer<ffi.Float> proj,
    int op, int mode, ffi.Pointer<ffi.Float> matrix);

typedef _GuizmoIntC = ffi.Int32 Function();
typedef _GuizmoIntD = int     Function();

typedef _DecomposeC = ffi.Void Function(
    ffi.Pointer<ffi.Float> matrix,
    ffi.Pointer<ffi.Float> translation,
    ffi.Pointer<ffi.Float> rotation,
    ffi.Pointer<ffi.Float> scale);
typedef _DecomposeD = void Function(
    ffi.Pointer<ffi.Float> matrix,
    ffi.Pointer<ffi.Float> translation,
    ffi.Pointer<ffi.Float> rotation,
    ffi.Pointer<ffi.Float> scale);

typedef _RecomposeC = ffi.Void Function(
    ffi.Pointer<ffi.Float> translation,
    ffi.Pointer<ffi.Float> rotation,
    ffi.Pointer<ffi.Float> scale,
    ffi.Pointer<ffi.Float> matrix);
typedef _RecomposeD = void Function(
    ffi.Pointer<ffi.Float> translation,
    ffi.Pointer<ffi.Float> rotation,
    ffi.Pointer<ffi.Float> scale,
    ffi.Pointer<ffi.Float> matrix);

// ---------------------------------------------------------------------------
// Binding class
// ---------------------------------------------------------------------------

class ImGuiBindings {
  final _WantInt_D  wantCaptureMouse;
  final _WantInt_D  wantCaptureKeyboard;
  final _BeginD     begin;
  final _VoidD      end;
  final _VoidD      separator;
  final _TextD      separatorText;
  final _SameLineD  sameLine;
  final _VoidD      spacing;
  final _VoidD      newLine;
  final _DummyD     dummy;
  final _TextD      text;
  final _TextColoredD textColored;
  final _TextD      textDisabled;
  final _ButtonD    button;
  final _SmallButtonD smallButton;
  final _SelectableD  selectable;
  final _CheckboxD  checkbox;
  final _DragFloat3D  dragFloat3;
  final _ColorEdit4D  colorEdit4;
  final _InputTextD   inputText;
  final _PushColorD   pushStyleColor;
  final _PopColorD    popStyleColor;
  final _PushItemWidthD pushItemWidth;
  final _VoidD          popItemWidth;
  final _SetNextWinPosD setNextWindowPos;
  final _SetNextWinSizeD setNextWindowSize;
  final _AlphaD         setNextWindowBgAlpha;

  // ImGuizmo
  final _GuizmoRectD  guizmoSetRect;
  final _ManipulateD  guizmoManipulate;
  final _GuizmoIntD   guizmoIsUsing;
  final _GuizmoIntD   guizmoIsOver;
  final _DecomposeD   guizmoDecompose;
  final _RecomposeD   guizmoRecompose;

  ImGuiBindings(ffi.DynamicLibrary lib)
      : wantCaptureMouse    = lib.lookupFunction<_WantInt_C,  _WantInt_D>('vkb_igui_want_capture_mouse'),
        wantCaptureKeyboard = lib.lookupFunction<_WantInt_C,  _WantInt_D>('vkb_igui_want_capture_keyboard'),
        begin               = lib.lookupFunction<_BeginC,     _BeginD>('vkb_igui_begin'),
        end                 = lib.lookupFunction<_VoidC,      _VoidD>('vkb_igui_end'),
        separator           = lib.lookupFunction<_VoidC,      _VoidD>('vkb_igui_separator'),
        separatorText       = lib.lookupFunction<_TextC,      _TextD>('vkb_igui_separator_text'),
        sameLine            = lib.lookupFunction<_SameLineC,  _SameLineD>('vkb_igui_same_line'),
        spacing             = lib.lookupFunction<_VoidC,      _VoidD>('vkb_igui_spacing'),
        newLine             = lib.lookupFunction<_VoidC,      _VoidD>('vkb_igui_new_line'),
        dummy               = lib.lookupFunction<_DummyC,     _DummyD>('vkb_igui_dummy'),
        text                = lib.lookupFunction<_TextC,      _TextD>('vkb_igui_text'),
        textColored         = lib.lookupFunction<_TextColoredC, _TextColoredD>('vkb_igui_text_colored'),
        textDisabled        = lib.lookupFunction<_TextC,      _TextD>('vkb_igui_text_disabled'),
        button              = lib.lookupFunction<_ButtonC,    _ButtonD>('vkb_igui_button'),
        smallButton         = lib.lookupFunction<_SmallButtonC, _SmallButtonD>('vkb_igui_small_button'),
        selectable          = lib.lookupFunction<_SelectableC,_SelectableD>('vkb_igui_selectable'),
        checkbox            = lib.lookupFunction<_CheckboxC,  _CheckboxD>('vkb_igui_checkbox'),
        dragFloat3          = lib.lookupFunction<_DragFloat3C,_DragFloat3D>('vkb_igui_drag_float3'),
        colorEdit4          = lib.lookupFunction<_ColorEdit4C,_ColorEdit4D>('vkb_igui_color_edit4'),
        inputText           = lib.lookupFunction<_InputTextC, _InputTextD>('vkb_igui_input_text'),
        pushStyleColor      = lib.lookupFunction<_PushColorC, _PushColorD>('vkb_igui_push_style_color'),
        popStyleColor       = lib.lookupFunction<_PopColorC,  _PopColorD>('vkb_igui_pop_style_color'),
        pushItemWidth       = lib.lookupFunction<_PushItemWidthC,_PushItemWidthD>('vkb_igui_push_item_width'),
        popItemWidth        = lib.lookupFunction<_VoidC,      _VoidD>('vkb_igui_pop_item_width'),
        setNextWindowPos    = lib.lookupFunction<_SetNextWinPosC, _SetNextWinPosD>('vkb_igui_set_next_window_pos'),
        setNextWindowSize   = lib.lookupFunction<_SetNextWinSizeC,_SetNextWinSizeD>('vkb_igui_set_next_window_size'),
        setNextWindowBgAlpha= lib.lookupFunction<_AlphaC,    _AlphaD>('vkb_igui_set_next_window_bg_alpha'),
        guizmoSetRect       = lib.lookupFunction<_GuizmoRectC,_GuizmoRectD>('vkb_guizmo_set_rect'),
        guizmoManipulate    = lib.lookupFunction<_ManipulateC,_ManipulateD>('vkb_guizmo_manipulate'),
        guizmoIsUsing       = lib.lookupFunction<_GuizmoIntC, _GuizmoIntD>('vkb_guizmo_is_using'),
        guizmoIsOver        = lib.lookupFunction<_GuizmoIntC, _GuizmoIntD>('vkb_guizmo_is_over'),
        guizmoDecompose     = lib.lookupFunction<_DecomposeC, _DecomposeD>('vkb_guizmo_decompose'),
        guizmoRecompose     = lib.lookupFunction<_RecomposeC, _RecomposeD>('vkb_guizmo_recompose');
}
