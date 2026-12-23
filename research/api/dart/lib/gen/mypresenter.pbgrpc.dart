// This is a generated file - do not edit.
//
// Generated from mypresenter.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:async' as $async;
import 'dart:core' as $core;

import 'package:grpc/service_api.dart' as $grpc;
import 'package:protobuf/protobuf.dart' as $pb;

import 'mypresenter.pb.dart' as $0;

export 'mypresenter.pb.dart';

@$pb.GrpcServiceName('mypresenter.Show')
class ShowClient extends $grpc.Client {
  /// The hostname for this service.
  static const $core.String defaultHost = '';

  /// OAuth scopes needed for the client.
  static const $core.List<$core.String> oauthScopes = [
    '',
  ];

  ShowClient(super.channel, {super.options, super.interceptors});

  $grpc.ResponseFuture<$0.Ack> go(
    $0.Command request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$go, request, options: options);
  }

  $grpc.ResponseStream<$0.Ack> ping(
    $async.Stream<$0.Command> request, {
    $grpc.CallOptions? options,
  }) {
    return $createStreamingCall(_$ping, request, options: options);
  }

  $grpc.ResponseStream<$0.Event> events(
    $0.Subscribe request, {
    $grpc.CallOptions? options,
  }) {
    return $createStreamingCall(_$events, $async.Stream.fromIterable([request]),
        options: options);
  }

  // method descriptors

  static final _$go = $grpc.ClientMethod<$0.Command, $0.Ack>(
      '/mypresenter.Show/Go',
      ($0.Command value) => value.writeToBuffer(),
      $0.Ack.fromBuffer);
  static final _$ping = $grpc.ClientMethod<$0.Command, $0.Ack>(
      '/mypresenter.Show/Ping',
      ($0.Command value) => value.writeToBuffer(),
      $0.Ack.fromBuffer);
  static final _$events = $grpc.ClientMethod<$0.Subscribe, $0.Event>(
      '/mypresenter.Show/Events',
      ($0.Subscribe value) => value.writeToBuffer(),
      $0.Event.fromBuffer);
}

@$pb.GrpcServiceName('mypresenter.Show')
abstract class ShowServiceBase extends $grpc.Service {
  $core.String get $name => 'mypresenter.Show';

  ShowServiceBase() {
    $addMethod($grpc.ServiceMethod<$0.Command, $0.Ack>(
        'Go',
        go_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.Command.fromBuffer(value),
        ($0.Ack value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.Command, $0.Ack>(
        'Ping',
        ping,
        true,
        true,
        ($core.List<$core.int> value) => $0.Command.fromBuffer(value),
        ($0.Ack value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.Subscribe, $0.Event>(
        'Events',
        events_Pre,
        false,
        true,
        ($core.List<$core.int> value) => $0.Subscribe.fromBuffer(value),
        ($0.Event value) => value.writeToBuffer()));
  }

  $async.Future<$0.Ack> go_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.Command> $request) async {
    return go($call, await $request);
  }

  $async.Future<$0.Ack> go($grpc.ServiceCall call, $0.Command request);

  $async.Stream<$0.Ack> ping(
      $grpc.ServiceCall call, $async.Stream<$0.Command> request);

  $async.Stream<$0.Event> events_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.Subscribe> $request) async* {
    yield* events($call, await $request);
  }

  $async.Stream<$0.Event> events($grpc.ServiceCall call, $0.Subscribe request);
}
