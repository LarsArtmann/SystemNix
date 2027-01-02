# Selftests for the operational scripts and pre-commit legs, plus the
# disko geometry guard, exit-contract checks, buildcache parity.
# Split out of flake.nix 2026-10-08.
{ inputs, root, ... }:
{
  perSystem =
    {
      pkgs,
      lib,
      ...
    }:
    {
      checks = {
        # The checks drive the built Home Assistant package and the patched
        # xiaomi-ble library, which nixpkgs ships for x86_64-linux only
        # (meta.platforms). On another system there is nothing to drive, and
        # evaluating the package there failed the darwin half of
        # `nix flake check --all-systems` (2026-12-20).
        xiaomi-ble-lywsd03mmc-connection-selftest =
          if !pkgs.stdenv.hostPlatform.isLinux then
            pkgs.runCommand "xiaomi-ble-lywsd03mmc-connection-selftest" { } ''
              echo "not run here: the xiaomi-ble python package exists on x86_64-linux only" > $out
            ''
          else
            let
              python = pkgs.python3.withPackages (ps: [ ps.xiaomi-ble ]);
              program = pkgs.writeText "xiaomi-ble-lywsd03mmc-connection-selftest.py" ''
                """Drive the patched library with a fake sensor: one connection kept, every frame decoded, both modes."""

                import asyncio
                import os
                import struct
                import subprocess
                import sys
                import time
                from types import SimpleNamespace

                import xiaomi_ble.parser as parser
                from home_assistant_bluetooth import BluetoothServiceInfo

                print("library:", parser.__file__)
                Data = parser.XiaomiBluetoothDeviceData
                if not hasattr(Data, "LYWSD03MMC_FRAMES_CHARACTERISTICS"):
                    print("listening for the frames of the sensor is missing")
                    sys.exit(1)

                ADDRESS = "A4:C1:38:48:87:4C"
                UUID = "0000fe95-0000-1000-8000-00805f9b34fb"
                FRAME = bytes.fromhex("30585b05014c874838c1a4280100")
                XIAOMI = "ebe0cc{}-7a0a-4b0c-8a1a-6ff2997da3a6"
                STORED, BATTERY, R7, RB, RC, R1, R9, RD7 = [
                    XIAOMI.format(part) for part in ("b9", "c4", "b7", "bb", "bc", "c1", "d9", "d7")
                ]
                STANDARD = "00002a{}-0000-1000-8000-00805f9b34fb"
                MODEL, SERIAL, FIRMWARE, HARDWARE, SOFTWARE, LEVEL, PARAMETERS = [
                    STANDARD.format(part) for part in ("24", "25", "26", "27", "28", "19", "04")
                ]
                READINGS = {
                    STORED: struct.pack("<ii", 25780, 3769),
                    BATTERY: bytes([100]),
                    LEVEL: bytes([99]),
                    MODEL: b"LYWSD03MMC",
                    SERIAL: b"GL-F1.0-CFMK-LB-ZCX-",
                    FIRMWARE: b"1.0.0_0109",
                    HARDWARE: b"B1.4",
                    SOFTWARE: b"0109",
                    PARAMETERS: struct.pack("<HHHH", 40, 80, 0, 400),
                    R7: bytes.fromhex("6e2d8c05"),
                    RB: bytes.fromhex("fc640000d0258c05eb002be9002b"),
                    RD7: bytes.fromhex("8c0a6c075514"),
                }
                # What the sensor displays: hundredths of a degree, percent, millivolt
                LIVE = struct.pack("<HBH", 2336, 43, 2985)
                # Its record frame: counter, time in milliseconds, tenths of a degree, zero, an unknown pair, zero, percent
                LOG = struct.pack("<iI", 22268, 80168400) + bytes([235, 0, 0x2E, 0x04, 0, 43])


                class Characteristic:
                    def __init__(self, uuid):
                        self.uuid = uuid
                        self.properties = ["read", "notify"]


                class Client:
                    def __init__(self):
                        self.is_connected = True
                        self.disconnected = False
                        self.reads = []
                        self.handlers = {}
                        self.services = SimpleNamespace(
                            characteristics={uuid: Characteristic(uuid) for uuid in (R1, RC, RB, R9, STORED)}
                        )

                    async def read_gatt_char(self, uuid):
                        self.reads.append(uuid)
                        return READINGS[uuid]

                    async def start_notify(self, characteristic, callback):
                        self.handlers[characteristic.uuid] = callback

                    async def disconnect(self):
                        self.disconnected = True
                        self.is_connected = False

                    def push(self, uuid, raw):
                        self.handlers[uuid](Characteristic(uuid), bytearray(raw))


                class PushingClient(Client):
                    """A sensor that pushes its displayed values shortly after a client listens."""

                    async def start_notify(self, characteristic, callback):
                        await super().start_notify(characteristic, callback)
                        if characteristic.uuid == R1:
                            asyncio.get_running_loop().call_later(0.01, self.push, R1, LIVE)


                clients = []
                loss_callbacks = []
                client_class = Client


                async def connect(client_class_, device, address, disconnected_callback=None):
                    clients.append(client_class())
                    if disconnected_callback is not None:
                        loss_callbacks.append(disconnected_callback)
                    return clients[-1]


                parser.establish_connection = connect


                class Device:
                    address = ADDRESS


                info = BluetoothServiceInfo(
                    name="LYWSD03MMC",
                    address=ADDRESS,
                    rssi=-68,
                    manufacturer_data={},
                    service_data={UUID: FRAME},
                    service_uuids=[UUID],
                    source="selftest",
                )


                def contains(actual, expected):
                    """Every expected value is in the dictionary under its key."""
                    wrong = {key: value for key, value in expected.items() if actual.get(key) != value}
                    assert not wrong, (wrong, actual)


                def values(update):
                    return {
                        key.key: round(value.native_value, 3) if isinstance(value.native_value, float) else value.native_value
                        for key, value in update.entity_values.items()
                    }


                # The defaults: a connection kept open, a read of the rest every minute
                assert (Data.LYWSD03MMC_MODE, Data.LYWSD03MMC_POLL_INTERVAL) == ("connected", 60.0)

                forwarded = []
                data = Data()
                data.LYWSD03MMC_FRAME_TIMEOUT = 0.05
                data.lywsd03mmc_frame_callback = lambda: forwarded.append(1)
                data.update(info)
                assert data.device_id == 0x055B and data.pending
                assert data.poll_needed(info, None) is True
                assert data.poll_needed(info, 0.0) is True, "a sensor that was never connected was not due for a read"
                assert data.lywsd03mmc_connected is False and data.lywsd03mmc_available() is False

                # The first read connects, listens everywhere the sensor pushes and reads everything it offers
                update = asyncio.run(data.async_poll(Device()))
                client = clients[-1]
                assert not client.disconnected and data.lywsd03mmc_connected, "the connection was closed after one read"
                assert sorted(client.handlers) == sorted([R1, RC, RB, R9, STORED]), sorted(client.handlers)
                assert sorted(client.reads) == sorted(READINGS), "a readable point of the sensor was not read"
                contains(values(update), {"battery": 100, "stored_temperature": 25.78, "stored_humidity": 37.69, "connection": 1.0})
                assert data.lywsd03mmc_available() is False, "a sensor that pushed nothing counts as available"
                # Connected, the rest of the sensor is read once a minute by the library's own clock
                assert data.poll_needed(info, 30.0) is False
                assert data.poll_needed(info, 61.0) is False, "the clock of the caller, not of the library, set the interval"
                data._lywsd03mmc_last_poll -= 61
                assert data.poll_needed(info, None) is True

                # Every frame it pushes is decoded and the displayed pair is handed on at once
                client.push(R1, LIVE)
                client.push(RC, LOG)
                client.push(R1, LIVE)
                assert len(forwarded) == 2, "a record frame was handed on like a displayed one, or a displayed frame was not"
                update = asyncio.run(data.async_poll(Device()))
                assert len(clients) == 1, "a read on an open connection connected again"
                assert sorted(client.reads[-2:]) == sorted([STORED, BATTERY]), client.reads[-2:]
                contains(values(update), {
                    "temperature": 23.36,
                    "humidity": 43,
                    "voltage": 2.985,
                    "frames": 2,
                    "log_counter": 22268,
                    "log_timer": 80168.4,
                    "log_temperature": 23.5,
                    "log_humidity": 43,
                    "log_unknown": 11780,
                })
                assert data.lywsd03mmc_available() is True
                # An advertisement of the sensor carries the newest frames to its host
                contains(values(data.update(info)), {"temperature": 23.36, "humidity": 43, "frames": 2, "connection": 1.0})
                attributes = data.lywsd03mmc_attributes()
                assert attributes["mode"] == "connected" and attributes["connected"] is True
                assert attributes["frames_received"] == 2 and attributes["frame_characteristics"] == {14: "ccbc", 5: "ccc1"}
                assert attributes["model"] == "LYWSD03MMC" and attributes["serial_number"] == "GL-F1.0-CFMK-LB-ZCX-"
                assert attributes["registers"]["ccb7"] == "6e2d8c05"
                # The units of the characteristic are 1.25 ms and 10 ms
                assert attributes["connection_parameters"] == {"interval_min_ms": 50.0, "interval_max_ms": 100.0, "slave_latency": 0, "supervision_timeout_ms": 4000}, attributes.get("connection_parameters")

                # The stored pair it keeps, pushed as eight bytes, is the same pair as read
                client.push(STORED, READINGS[STORED])
                assert len(forwarded) == 3, "the stored pair was not handed on"

                # The sensor lets go: the loss is handed on and the next read connects again
                loss_callbacks[-1](client)
                assert data.lywsd03mmc_connected is False and data.lywsd03mmc_attributes()["disconnects"] == 1
                assert len(forwarded) == 4, "a lost connection was not handed on"
                assert data.poll_needed(info, 0.0) is True, "a sensor without a connection was not due for a read at once"
                asyncio.run(data.async_poll(Device()))
                assert len(clients) == 2 and data.lywsd03mmc_connected, "a lost connection was not made again"

                # Two reads at once while the link is down: the second never
                # makes a connection of its own
                loss_callbacks[-1](clients[-1])

                async def slow_connect(*args, **kwargs):
                    await asyncio.sleep(0.05)
                    return await connect(*args, **kwargs)


                async def together():
                    return await asyncio.gather(data.async_poll(Device()), data.async_poll(Device()))


                parser.establish_connection = slow_connect
                first, second = asyncio.run(together())
                assert len(clients) == 3, "a second read while one was on its way connected again"
                # The values of an update are read when the host asks for them
                assert "connection" in values(second) and values(first)["connection"] == 1.0, "a read that gave way answered nothing"
                parser.establish_connection = connect
                loss_callbacks[-1](clients[-1])

                # The sensor lets go again, and BlueZ holds no object of it: the
                # connection is looked for again before the read gives up
                loss_callbacks[-1](clients[-1])
                attempts = []
                data.LYWSD03MMC_CONNECT_TIMEOUT = 0.2

                async def gone(*args, **kwargs):
                    attempts.append(1)
                    raise parser.BleakNotFoundError("The device disappeared")

                parser.establish_connection = gone
                update = asyncio.run(data.async_poll(Device()))
                assert data.lywsd03mmc_connected is False and len(attempts) >= 2, len(attempts)
                assert values(update)["connection"] == 0.0
                asyncio.run(data.async_close())
                assert data.lywsd03mmc_connected is False

                # A sensor that broadcasts its values is left alone
                broadcasting = Data()
                broadcasting.device_id = 0x055B
                broadcasting.pending = False
                assert broadcasting.poll_needed(info, None) is False

                # A sensor that is switched off in the settings is left alone
                switched_off = Data()
                switched_off.LYWSD03MMC_MODE = "off"
                switched_off.update(info)
                assert switched_off.pending is True and switched_off.poll_needed(info, None) is False, "a switched-off sensor is still asked for"

                # The other mode: one connection per read, closed after the displayed pair arrived
                Data.LYWSD03MMC_MODE = "polled"
                Data.LYWSD03MMC_POLL_INTERVAL = 300.0
                parser.establish_connection = connect
                client_class = PushingClient
                clients.clear()
                polled = Data()
                polled.LYWSD03MMC_FRAME_TIMEOUT = 1.0
                polled.update(info)
                assert polled.poll_needed(info, 0.0) is True
                update = asyncio.run(polled.async_poll(Device()))
                assert clients[-1].disconnected and polled.lywsd03mmc_connected is False, "a read on schedule kept the connection open"
                assert polled.lywsd03mmc_available() is True, "a reading of this interval reads as stale between two polls"
                polled._lywsd03mmc_frame = (time.monotonic() - 1000, polled._lywsd03mmc_frame[1])
                assert polled.lywsd03mmc_available() is False, "a reading older than three intervals reads as current"
                contains(values(update), {"temperature": 23.36, "humidity": 43, "voltage": 2.985, "battery": 100, "frames": 1})
                assert polled.poll_needed(info, None) is False
                polled._lywsd03mmc_last_poll -= 301
                assert polled.poll_needed(info, None) is True, "a sensor read on schedule was never read again"
                Data.LYWSD03MMC_MODE = "connected"
                Data.LYWSD03MMC_POLL_INTERVAL = 60.0


                def setting(environment):
                    """Import the library once more with these variables set."""
                    code = "import xiaomi_ble.parser as p; d = p.XiaomiBluetoothDeviceData; print(d.LYWSD03MMC_MODE, d.LYWSD03MMC_POLL_INTERVAL)"
                    result = subprocess.run([sys.executable, "-c", code], env={**os.environ, **environment}, capture_output=True, text=True)
                    return result.returncode, result.stdout.strip(), result.stderr


                MODE, INTERVAL = "XIAOMI_BLE_LYWSD03MMC_MODE", "XIAOMI_BLE_LYWSD03MMC_INTERVAL"
                assert setting({})[1] == "connected 60.0"
                assert setting({MODE: "polled"})[1] == "polled 300.0"
                assert setting({MODE: "polled", INTERVAL: "60"})[1] == "polled 60.0"
                assert setting({MODE: "connected", INTERVAL: "10"})[1] == "connected 10.0"
                assert setting({MODE: "off"})[1] == "off 300.0"
                refused = setting({MODE: "forever"})
                assert refused[0] != 0 and MODE in refused[2], refused
                refused = setting({INTERVAL: "0"})
                assert refused[0] != 0 and INTERVAL in refused[2], refused
                refused = setting({INTERVAL: "soon"})
                assert refused[0] != 0 and INTERVAL in refused[2], refused
                print("ok", sys.argv[1])
              '';
            in
            pkgs.runCommand "xiaomi-ble-lywsd03mmc-connection-selftest"
              {
                nativeBuildInputs = [
                  python
                  pkgs.patch
                ];
                inherit program;
                patchFile = ../../../pkgs/xiaomi-ble-lywsd03mmc-connection.patch;
                patched = pkgs.python3Packages.xiaomi-ble;
                inherit (python) sitePackages;
              }
              ''
                set -eu
                ${python}/bin/python "$program" patched

                # The same program on the unpatched library must refuse
                mkdir -p "$NIX_BUILD_TOP/pristine/xiaomi_ble"
                cp "$patched/$sitePackages"/xiaomi_ble/*.py "$NIX_BUILD_TOP/pristine/xiaomi_ble/"
                chmod -R u+w "$NIX_BUILD_TOP/pristine"
                (cd "$NIX_BUILD_TOP/pristine" && patch -p2 -R < "$patchFile")
                status=0
                PYTHONPATH="$NIX_BUILD_TOP/pristine" ${python}/bin/python "$program" pristine > "$NIX_BUILD_TOP/pristine.out" 2>&1 || status=$?
                test "$status" = 1
                grep -q "pristine/xiaomi_ble/parser.py" "$NIX_BUILD_TOP/pristine.out"
                grep -q "listening for the frames of the sensor is missing" "$NIX_BUILD_TOP/pristine.out"
                touch $out
              '';

        # Linux only, like the check above.
        home-assistant-xiaomi-ble-lywsd03mmc-connection-selftest =
          if !pkgs.stdenv.hostPlatform.isLinux then
            pkgs.runCommand "home-assistant-xiaomi-ble-lywsd03mmc-connection-selftest" { } ''
              echo "not run here: home-assistant exists on x86_64-linux only" > $out
            ''
          else
            let
              python = pkgs.python3.withPackages (ps: [
                ps.xiaomi-ble
                ps.aiousbwatcher
                ps.serialx
              ]);
              program = pkgs.writeText "home-assistant-xiaomi-ble-lywsd03mmc-connection-selftest.py" ''
                """Drive the integration's entry setup with fakes and prove a sensor on a kept-open connection yields every reading as an entity."""

                import asyncio
                import importlib.util
                import os
                import struct
                import sys
                import time
                from types import SimpleNamespace

                import bleak
                import homeassistant.components.bluetooth.active_update_processor as active_processor
                import homeassistant.components.bluetooth.passive_update_processor as passive_processor
                import homeassistant.components.bluetooth.update_coordinator as update_coordinator
                from home_assistant_bluetooth import BluetoothServiceInfo
                from habluetooth.models import BluetoothServiceInfoBleak

                MODE, MODULE = sys.argv[1], sys.argv[2]

                import homeassistant.components  # noqa: E402  (the namespace the module belongs to)

                spec = importlib.util.spec_from_file_location("homeassistant.components.xiaomi_ble", MODULE)
                spec.submodule_search_locations = [os.path.dirname(MODULE)]
                component = importlib.util.module_from_spec(spec)
                sys.modules[spec.name] = component
                spec.loader.exec_module(component)
                print("component:", component.__file__)

                sensor_spec = importlib.util.spec_from_file_location(
                    "homeassistant.components.xiaomi_ble.sensor",
                    os.path.join(os.path.dirname(MODULE), "sensor.py"),
                )
                sensor = importlib.util.module_from_spec(sensor_spec)
                sys.modules[sensor_spec.name] = sensor
                sensor_spec.loader.exec_module(sensor)

                ADDRESS = "A4:C1:38:48:87:4C"
                UUID = "0000fe95-0000-1000-8000-00805f9b34fb"
                FRAME = bytes.fromhex("30585b05014c874838c1a4280100")
                XIAOMI = "ebe0cc{}-7a0a-4b0c-8a1a-6ff2997da3a6"
                STORED, BATTERY, R7, RB, RC, R1, R9, RD7 = [
                    XIAOMI.format(part) for part in ("b9", "c4", "b7", "bb", "bc", "c1", "d9", "d7")
                ]
                STANDARD = "00002a{}-0000-1000-8000-00805f9b34fb"
                MODEL, SERIAL, FIRMWARE, HARDWARE, SOFTWARE, LEVEL, PARAMETERS = [
                    STANDARD.format(part) for part in ("24", "25", "26", "27", "28", "19", "04")
                ]
                READINGS = {
                    STORED: struct.pack("<ii", 25780, 3769),
                    BATTERY: bytes([100]),
                    LEVEL: bytes([99]),
                    MODEL: b"LYWSD03MMC",
                    SERIAL: b"GL-F1.0-CFMK-LB-ZCX-",
                    FIRMWARE: b"1.0.0_0109",
                    HARDWARE: b"B1.4",
                    SOFTWARE: b"0109",
                    PARAMETERS: struct.pack("<HHHH", 40, 80, 0, 400),
                    R7: bytes.fromhex("6e2d8c05"),
                    RB: bytes.fromhex("fc640000d0258c05eb002be9002b"),
                    RD7: bytes.fromhex("8c0a6c075514"),
                }
                # What the sensor displays: hundredths of a degree, percent, millivolt
                LIVE = struct.pack("<HBH", 2336, 43, 2985)
                LOG = struct.pack("<iI", 22268, 80168400) + bytes([235, 0, 0x2E, 0x04, 0, 43])


                def contains(actual, expected):
                    """Every expected value is in the dictionary under its key."""
                    wrong = {key: value for key, value in expected.items() if actual.get(key) != value}
                    assert not wrong, (wrong, actual)


                class Characteristic:
                    def __init__(self, uuid):
                        self.uuid = uuid
                        self.properties = ["read", "notify"]


                class Client:
                    def __init__(self):
                        self.is_connected = True
                        self.disconnected = False
                        self.reads = []
                        self.handlers = {}
                        self.services = SimpleNamespace(
                            characteristics={uuid: Characteristic(uuid) for uuid in (R1, RC, RB, R9, STORED)}
                        )

                    async def read_gatt_char(self, uuid):
                        self.reads.append(uuid)
                        return READINGS[uuid]

                    async def start_notify(self, characteristic, callback):
                        self.handlers[characteristic.uuid] = callback

                    async def disconnect(self):
                        self.disconnected = True
                        self.is_connected = False

                    def push(self, uuid, raw):
                        self.handlers[uuid](Characteristic(uuid), bytearray(raw))


                clients = []
                loss_callbacks = []


                async def connect(client_class, device, address, disconnected_callback=None):
                    clients.append(Client())
                    if disconnected_callback is not None:
                        loss_callbacks.append(disconnected_callback)
                    return clients[-1]


                parser = importlib.import_module("xiaomi_ble.parser")
                parser.establish_connection = connect
                DEVICE = bleak.BLEDevice(ADDRESS, "LYWSD03MMC", details=None)
                ADVERT = bleak.AdvertisementData(
                    local_name="LYWSD03MMC",
                    manufacturer_data={},
                    service_data={UUID: FRAME},
                    service_uuids=[UUID],
                    tx_power=None,
                    rssi=-68,
                    platform_data={},
                )
                service_info = BluetoothServiceInfoBleak(
                    name="LYWSD03MMC",
                    address=ADDRESS,
                    rssi=-68,
                    manufacturer_data={},
                    service_data={UUID: FRAME},
                    service_uuids=[UUID],
                    source="selftest",
                    device=DEVICE,
                    advertisement=ADVERT,
                    connectable=False,
                    time=time.time(),
                    tx_power=None,
                )

                registered_change = []
                registered_every = []
                scheduled = []
                created = []
                unloads = []
                lookup = {"allowed": True}


                async def forward_setups(entry, platforms):
                    return None


                async def unload_platforms(entry, platforms):
                    unloads.append(platforms)


                class Task:
                    """What the host hands back for a task it created."""

                    def __init__(self, coroutine, name):
                        self.coroutine, self.name, self.cancelled = coroutine, name, False

                    def cancel(self):
                        self.cancelled = True


                hass = SimpleNamespace(
                    state=component.CoreState.running,
                    is_stopping=False,
                    data={
                        passive_processor.PASSIVE_UPDATE_PROCESSOR: passive_processor.PassiveBluetoothProcessorData(
                            coordinators=set(), all_restore_data={}
                        )
                    },
                    config_entries=SimpleNamespace(
                        async_forward_entry_setups=forward_setups,
                        async_update_entry=lambda entry, **kwargs: None,
                        async_unload_platforms_or_raise=unload_platforms,
                    ),
                    async_create_task=lambda coroutine, name=None: created.append(Task(coroutine, name)) or created[-1],
                )


                def register_change(hass_, callback, matcher=None, mode=None, **kwargs):
                    registered_change.append((callback, dict(matcher or {}), mode))
                    return lambda: None


                def register_every(hass_, callback, address):
                    registered_every.append((callback, address))
                    return lambda: None


                component.async_register_advertisement_callback = register_every
                component.async_ble_device_from_address = lambda hass_, address, connectable: DEVICE if lookup["allowed"] else None
                component.dr.async_get = lambda hass_: None
                for module in (update_coordinator, passive_processor, active_processor):
                    if hasattr(module, "async_register_callback"):
                        module.async_register_callback = register_change
                    if hasattr(module, "async_track_unavailable"):
                        module.async_track_unavailable = lambda *args, **kwargs: (lambda: None)
                    if hasattr(module, "async_register_advertisement_callback"):
                        module.async_register_advertisement_callback = register_every
                    if hasattr(module, "async_address_present"):
                        module.async_address_present = lambda hass_, address, connectable: True
                    if hasattr(module, "async_last_service_info"):
                        module.async_last_service_info = lambda *args, **kwargs: service_info

                entry = SimpleNamespace(
                    unique_id=ADDRESS,
                    data={},
                    runtime_data=None,
                    async_on_unload=lambda cancel: None,
                )
                asyncio.run(component.async_setup_entry(hass, entry))
                coordinator = entry.runtime_data
                data = coordinator.device_data
                assert data.lywsd03mmc_frame_callback is not None, "a frame the sensor pushes never reaches the entities"
                assert data.lywsd03mmc_device_callback is not None, "a retry of the connection never gets a freshly seen device"
                timers = [task for task in created if task.name == "xiaomi_ble poll on timer"]
                assert len(timers) == 1, [task.name for task in created]
                schedule = coordinator._debounced_poll.async_schedule_call


                def counted_schedule(*args, **kwargs):
                    scheduled.append(time.monotonic())


                coordinator._debounced_poll.async_schedule_call = counted_schedule

                every = [(callback, address) for callback, address in registered_every if address == ADDRESS]
                assert every, "the integration never asked for every advertisement of its address: the sensor's poll is never re-scheduled"
                per_advertisement = every[0][0]
                print("subscribed to every advertisement of", ADDRESS)

                # Before the sensor's first frame nothing is known about it
                per_advertisement(service_info)
                assert scheduled == [], scheduled

                # The change-driven path: the first frame is processed and a read is due
                coordinator._async_handle_bluetooth_event(service_info, component.BluetoothChange.ADVERTISEMENT)
                assert data.device_id == 0x055B and data.pending, (data.device_id, data.pending)
                assert len(scheduled) == 1, scheduled

                # The read: the connection is made and kept
                asyncio.run(coordinator._async_poll())
                assert coordinator.last_poll_successful is True
                client = clients[-1]
                assert not client.disconnected and data.lywsd03mmc_connected, "the integration let go of the sensor after one read"
                assert data.pending, "a sensor that pushed nothing counts as read"

                # The sensor platform's processor, registered the way its setup does it
                processor = sensor.XiaomiPassiveBluetoothDataProcessor(sensor.sensor_update_to_bluetooth_data_update)
                coordinator.async_register_processor(processor, sensor.SensorEntityDescription)
                dispatched = []
                added = []
                processor.async_add_listener(dispatched.append)
                processor.async_add_entities_listener(sensor.XiaomiBluetoothSensorEntity, added.extend)

                # A frame arrives: it reaches the entities at once, without a read
                client.push(R1, LIVE)
                client.push(RC, LOG)
                assert data.pending is False and data.poll_for_values is True
                assert len(dispatched) == 1, "a frame the sensor pushed was not handed to the entities"
                handed = {
                    key.key: value
                    for key, value in dispatched[0].entity_data.items()
                }
                contains(handed, {"temperature": 23.36, "humidity": 43, "voltage": 2.985})

                # BlueZ holds no object of a sensor that is connected and not advertising
                lookup["allowed"] = False
                update = asyncio.run(coordinator._poll_method(service_info))
                assert len(clients) == 1, "a read on an open connection connected again"
                lookup["allowed"] = True
                processor.async_handle_update(update)
                values = {key.key: value.native_value for key, value in update.entity_values.items()}
                contains(values, {
                    "temperature": 23.36,
                    "humidity": 43,
                    "voltage": 2.985,
                    "stored_temperature": 25.78,
                    "stored_humidity": 37.69,
                    "log_unknown": 11780,
                    "battery": 100,
                    "frames": 1,
                })

                # Every value the library reported so far is an entity of the
                # platform, and one that names no device class carries a name
                keys = {key.key: key for key in processor.entity_data}
                # The unit of a value is part of its key: temperature and its degree, for one
                expected = ["temperature", "humidity", "voltage", "battery", "stored_temperature", "stored_humidity", "log_counter", "log_timer", "log_temperature", "log_humidity", "log_unknown", "frames", "connection"]
                missing = [name for name in expected if not any(key == name or key.startswith(name + "_") for key in keys)]
                assert not missing, "a value of the sensor never became an entity: " + ", ".join(missing)
                descriptionless = sorted(key.key for key in keys.values() if key not in processor.entity_descriptions)
                assert not descriptionless, "a value of the sensor reached the platform without an entity: " + ", ".join(descriptionless)
                unnamed = sorted(
                    key.key
                    for key in keys.values()
                    if (description := processor.entity_descriptions[key]).device_class is None
                    and description.translation_key is None
                    and description.name is None
                    and processor.entity_names.get(key) is None
                )
                assert not unnamed, "an entity of the sensor has no name: " + ", ".join(unnamed)
                assert processor.entity_descriptions[keys["connection"]].options == ["connected", "disconnected"]

                # The entities the platform made of these values
                entities = {entity.entity_key.key: entity for entity in added}
                assert set(keys) <= set(entities), sorted(set(keys) - set(entities))
                connection = entities["connection"]
                frames = entities["frames"]
                temperature = entities[next(key for key in entities if key.startswith("temperature"))]
                assert connection.native_value == "connected" and connection.available is True
                assert frames.extra_state_attributes["connected"] is True and frames.extra_state_attributes["frames_received"] == 1
                assert frames.extra_state_attributes["model"] == "LYWSD03MMC"
                assert temperature.available is True and temperature.extra_state_attributes == {}

                # The sensor lets go: its readings last a minute, its connection says so at once
                loss_callbacks[-1](client)
                assert connection.native_value == "disconnected" and connection.available is True
                assert temperature.available is True, "a reading of this minute was hidden at once"
                data._lywsd03mmc_frame = (time.monotonic() - 120, LIVE)
                assert temperature.available is False, "a reading older than a minute is shown as current"

                # In the polled mode a reading stays current for three intervals
                data.LYWSD03MMC_MODE = "polled"
                data.LYWSD03MMC_POLL_INTERVAL = 300
                data._lywsd03mmc_frame = (time.monotonic() - 800, LIVE)
                assert temperature.available is True, "a reading of the last intervals was hidden between two polls"
                data._lywsd03mmc_frame = (time.monotonic() - 1000, LIVE)
                assert temperature.available is False, "a reading older than three intervals is shown as current"
                data._lywsd03mmc_frame = (time.monotonic() - 120, LIVE)
                data.LYWSD03MMC_MODE = "connected"
                data.LYWSD03MMC_POLL_INTERVAL = 60

                # Without a connection the sensor is asked again at once, on every advertisement
                for _ in range(3):
                    per_advertisement(service_info)
                assert len(scheduled) == 4, "a sensor whose connection just broke was not asked again at once"
                asyncio.run(coordinator._async_poll())
                assert len(clients) == 2 and data.lywsd03mmc_connected, "a lost connection was not made again"

                # The sensor repeats one frame while connected: right after a read the minute is not over
                for _ in range(3):
                    per_advertisement(service_info)
                assert len(scheduled) == 4, scheduled

                # A minute later the next read is due
                data._lywsd03mmc_last_poll -= 61
                per_advertisement(service_info)
                assert len(scheduled) == 5, scheduled

                # Not while Home Assistant is starting
                data._lywsd03mmc_last_poll -= 61
                hass.state = component.CoreState.starting
                per_advertisement(service_info)
                assert len(scheduled) == 5, scheduled
                hass.state = component.CoreState.running

                # A sensor that broadcasts its values is left alone
                data.poll_for_values = False
                data.pending = False
                data._lywsd03mmc_last_poll -= 61
                per_advertisement(service_info)
                assert len(scheduled) == 5, scheduled
                data.poll_for_values = True

                # The timer keeps asking while the sensor is connected and does not advertise
                data._lywsd03mmc_last_poll -= 61
                data.LYWSD03MMC_POLL_INTERVAL = 0.01


                async def run_timer():
                    task = asyncio.create_task(timers[0].coroutine)
                    await asyncio.sleep(0.2)
                    task.cancel()
                    try:
                        await task
                    except asyncio.CancelledError:
                        pass


                asyncio.run(run_timer())
                assert len(scheduled) >= 8, "the timer never asked for a read of a connected sensor"
                before = len(scheduled)

                # A sensor that does not answer: the entities learn of it and the next advertisement asks again
                loss_callbacks[-1](clients[-1])

                async def failing_connect(client_class, device, address, **kwargs):
                    raise parser.BleakError("sensor not answering")


                parser.establish_connection = failing_connect
                asyncio.run(coordinator._async_poll())
                assert data.lywsd03mmc_connected is False
                assert dispatched[-1].entity_data[keys["connection"]] == 0.0, "a sensor that could not be reached still counts as connected"
                per_advertisement(service_info)
                assert len(scheduled) == before + 1, scheduled

                # Unloading the entry lets go of the sensor
                parser.establish_connection = connect
                asyncio.run(coordinator._async_poll())
                assert data.lywsd03mmc_connected
                asyncio.run(component.async_unload_entry(hass, entry))
                assert len(unloads) == 1, unloads
                assert timers[0].cancelled, "the timer of an unloaded entry keeps asking for the sensor"
                assert data.lywsd03mmc_connected is False and clients[-1].disconnected, "unloading kept the sensor connected"
                print("ok", MODE)
              '';
            in
            pkgs.runCommand "home-assistant-xiaomi-ble-lywsd03mmc-connection-selftest"
              {
                nativeBuildInputs = [
                  python
                  pkgs.patch
                ];
                inherit program;
                homeAssistant = pkgs.home-assistant;
                componentPatchFile = ../../../pkgs/home-assistant-xiaomi-ble-lywsd03mmc-connection.patch;
                inherit (python) sitePackages;
              }
              ''
                set -eu
                component="$homeAssistant/$sitePackages/homeassistant/components/xiaomi_ble/__init__.py"
                core_dirs=$(grep -o "/nix/store/[a-z0-9]*-[^'\" ]*site-packages" "$homeAssistant/bin/.hass-wrapped" | sort -u | paste -sd: -)
                test "$(printf '%s\n' "$core_dirs" | tr ':' '\n' | wc -l)" -gt 100
                export PYTHONPATH="$homeAssistant/$sitePackages:$core_dirs:$sitePackages"
                python "$program" patched "$component"

                # The same program on the unpatched component must refuse
                pristine="$NIX_BUILD_TOP/pristine"
                mkdir -p "$pristine"
                cp -r "$(dirname "$component")" "$pristine/xiaomi_ble"
                chmod -R u+w "$pristine"
                (cd "$pristine" && patch -p3 -f -R < "$componentPatchFile")
                status=0
                python "$program" pristine "$pristine/xiaomi_ble/__init__.py" > "$NIX_BUILD_TOP/pristine.out" 2>&1 || status=$?
                test "$status" = 1
                grep -q "a frame the sensor pushes never reaches the entities" "$NIX_BUILD_TOP/pristine.out"
                touch $out
              '';

        # How the monitor is read reaches the unit of Home Assistant: the
        # settings of the host, the other mode and the interval through the
        # same option, and the mode off once the monitor is switched off
        home-assistant-xiaomi-monitor-env-selftest =
          let
            inherit (inputs.self) nixosConfigurations;
            environment =
              extra:
              (nixosConfigurations.evo-x2.extendModules { modules = [ extra ]; })
              .config.systemd.services.home-assistant.serviceConfig.Environment or [ ];
            has = lines: name: builtins.any (line: lib.strings.hasPrefix name line) lines;
            live =
              nixosConfigurations.evo-x2.config.systemd.services.home-assistant.serviceConfig.Environment or [ ];
            polled = environment {
              services.home-assistant.xiaomiMonitor = {
                enable = true;
                mode = "polled";
                pollIntervalSeconds = 300;
              };
            };
            off = environment { services.home-assistant.xiaomiMonitor.enable = lib.mkForce false; };
            findings = [
              (lib.optionalString (
                !(has live "XIAOMI_BLE_LYWSD03MMC_MODE=connected")
              ) "evo-x2 does not hand the connected mode to Home Assistant\n")
              (lib.optionalString (has live "XIAOMI_BLE_LYWSD03MMC_INTERVAL=") "evo-x2 hands an interval that the option leaves at its default\n")
              (lib.optionalString (
                !(has polled "XIAOMI_BLE_LYWSD03MMC_MODE=polled")
              ) "the polled mode does not reach the unit\n")
              (lib.optionalString (
                !(has polled "XIAOMI_BLE_LYWSD03MMC_INTERVAL=300")
              ) "the interval of the polled mode does not reach the unit\n")
              (lib.optionalString (
                !(has off "XIAOMI_BLE_LYWSD03MMC_MODE=off")
              ) "a monitor that is switched off is not left alone\n")
              (lib.optionalString (has off "XIAOMI_BLE_LYWSD03MMC_INTERVAL=") "a monitor that is switched off still hands an interval to Home Assistant\n")
            ];
          in
          pkgs.runCommand "home-assistant-xiaomi-monitor-env-selftest" { } (
            if builtins.concatStringsSep "" findings == "" then
              "touch $out"
            else
              ''
                printf '%s' "${builtins.concatStringsSep "" findings}" >&2
                exit 1
              ''
          );

        # disko geometry spec guard (Phase-2 plan T16.2/T16.3):
        # eval-checks diskoConfigurations.samsung-tlc against the LIVE
        # geometry and asserts the flake-discovery trap stays closed —
        # the disko config must never be reachable from
        # nixosConfigurations (an imported disko module would make
        # `disko --flake .#evo-x2` apply destructive modes).
        disko-samsung-tlc =
          let
            inherit (inputs.self.diskoConfigurations.samsung-tlc.disko.devices.disk.samsung-tlc) content device;
            inherit (content.partitions) esp main;
            evoConfigOptions = inputs.self.nixosConfigurations.evo-x2.options;
            geometryGuards =
              assert device == "/dev/disk/by-id/nvme-Samsung_SSD_970_EVO_Plus_1TB_S4EWNX0RA01856V";
              assert content.type == "gpt";
              assert esp.type == "EF00" && esp.size == "4G";
              assert esp.content.format == "vfat";
              assert esp.content.mountpoint == null;
              assert lib.elem "-n" esp.content.extraArgs && lib.elem "SAMSUNG-EFI" esp.content.extraArgs;
              assert main.content.type == "btrfs";
              assert lib.elem "-L" main.content.extraArgs && lib.elem "tlc" main.content.extraArgs;
              # toplevel (subvolid=5) at /mnt/hot — hot/<name> service
              # subvols are created THROUGH it, never a named subvol
              assert main.content.mountpoint == "/mnt/hot";
              assert main.content.subvolumes ? "/nix";
              assert main.content.subvolumes ? "/users/lars/cache/nix";
              assert main.content.subvolumes ? "/users/lars/tmp";
              assert !(evoConfigOptions ? disko);
              true;
          in
          builtins.deepSeq geometryGuards (
            pkgs.runCommand "disko-samsung-tlc-check" { } ''
              echo "samsung-tlc disko geometry + discovery-trap guard OK" > $out
            ''
          );

        # The pre-deploy §10 metric-absence classifier decides whether a
        # deploy is BLOCKED — twice on 2026-09-02 the downgrade branches
        # (node_textfile_scrape_error, forgejo scan-failed) had no tests
        # and blocked the deploy carrying their own fix. This check runs
        # the fixture selftest THROUGH nix so the tested artifact is the
        # same file pre-deploy-check.sh sources (never trust a script
        # test that greps its own copy).
        pre-deploy-metrics-selftest = pkgs.runCommand "pre-deploy-metrics-selftest" { } ''
          # Stage the repo layout the test script sources from
          # (it resolves scripts/lib/ relative to its own path — a bare
          # store file has no sibling lib).
          scratch=$(mktemp -d)
          mkdir -p "$scratch/scripts/lib"
          cp ${root}/scripts/test-pre-deploy-metrics.sh "$scratch/scripts/test-pre-deploy-metrics.sh"
          cp ${root}/scripts/lib/metrics-gate.sh "$scratch/scripts/lib/metrics-gate.sh"
          ${pkgs.bash}/bin/bash "$scratch/scripts/test-pre-deploy-metrics.sh"
          touch $out
        '';

        # display-manager-heal fixture selftest (2026-12-18): the healer's
        # user-bus calls are stubbed so the root-context blind spot is proven
        # off-host (the live healer logged "no stale session units" while a
        # stale niri blocked every login). Every leg asserts the observable
        # call log: target stop before units, env scrub, socket cleanup,
        # unreachable-bus WARN, closing-greeter reap and survivor WARN.
        display-manager-heal-selftest =
          pkgs.runCommand "display-manager-heal-selftest"
            {
              nativeBuildInputs = [
                pkgs.coreutils
                pkgs.gawk
                pkgs.gnugrep
                pkgs.gnused
              ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/scripts"
              cp ${root}/scripts/test-display-manager-heal.sh "$scratch/scripts/test-display-manager-heal.sh"
              cp ${root}/scripts/display-manager-heal.sh "$scratch/scripts/display-manager-heal.sh"
              ${pkgs.bash}/bin/bash "$scratch/scripts/test-display-manager-heal.sh"
              touch $out
            '';

        # Selftest of scripts/fix-nixpkgs-lock.sh (2026-12-18): the tarball-regression
        # recovery must address the ROOT nixpkgs node. The root key carries a
        # suffix whenever other inputs lock their own nixpkgs (nixpkgs_14 on
        # 2026-12-17) while the bare key belongs to a nested copy, so the bare
        # read repaired nothing. Three legs: regressed root repaired in place,
        # healthy lock byte-identical, the bare-key mutation caught. A stub nix
        # keeps the build offline.
        fix-nixpkgs-lock-selftest = pkgs.runCommand "fix-nixpkgs-lock-selftest" { } ''
          scratch=$(mktemp -d)
          mkdir -p "$scratch/scripts"
          cp ${root}/scripts/fix-nixpkgs-lock.sh "$scratch/scripts/fix-nixpkgs-lock.sh"
          cp ${root}/scripts/test-fix-nixpkgs-lock.sh "$scratch/scripts/test-fix-nixpkgs-lock.sh"
          export PATH=${pkgs.jq}/bin:${pkgs.bash}/bin:$PATH
          ${pkgs.bash}/bin/bash "$scratch/scripts/test-fix-nixpkgs-lock.sh" "$scratch/scripts/fix-nixpkgs-lock.sh"
          touch $out
        '';

        # Selftest of scripts/extra1-apfs-copy.sh (2026-12-10): the tool that
        # copies an APFS volume to the pool and then proves what landed
        # (entry list, all-zero scan, optional checksum pass). Fifteen
        # cases, nine mutation legs and a comment-only control; no root, no
        # pool and no APFS disk, because the legs run the script in its
        # fixture mode. PATH is exactly what the apfs-copy app declares, so a
        # tool the script calls but the app does not declare fails here.
        extra1-copy-selftest = pkgs.runCommand "extra1-copy-selftest" { } ''
          export PATH="${pkgs.bash}/bin:${pkgs.coreutils}/bin:${pkgs.diffutils}/bin:${pkgs.findutils}/bin:${pkgs.gnugrep}/bin:${pkgs.gnused}/bin:${pkgs.rsync}/bin:${pkgs.util-linux}/bin"
          scratch=$(mktemp -d)
          mkdir -p "$scratch/scripts"
          cp ${root}/scripts/extra1-apfs-copy.sh "$scratch/scripts/extra1-apfs-copy.sh"
          cp ${root}/scripts/test-extra1-copy.sh "$scratch/scripts/test-extra1-copy.sh"
          ${pkgs.bash}/bin/bash "$scratch/scripts/test-extra1-copy.sh"
          touch $out
        '';

        # Selftest of scripts/phone-backup.sh (2026-12-19; first run on a
        # real phone 2026-12-21): the tool that copies a phone's shared
        # storage over adb to the pool and then proves what landed against
        # the phone's own listing. Thirty-six cases (a fake adb answers
        # like the content command of Android over a fixture tree whose
        # root is a symlink, as /sdcard is on a phone; refusals, a stall, a
        # listing that goes silent, a message of the phone while its entries
        # are listed, a phone that keeps its app directories' list, a
        # vanished file, resume, hard links, a signal, the lock, a phone that
        # answers nothing once, a pull that meets that blink, one phone on
        # two transports, two phones, and the tables the adb shell may read:
        # every value whole, --no-records, a column the phone would not
        # read, rows that come or go, a phone that stops answering, an
        # answer that ends early, a line inside a value that looks like the
        # start of a row, a whole answer the phone cut short, lines inside
        # values that would outvote a column, a table without a row),
        # thirty-seven mutation legs and a comment-only control; no phone,
        # no pool and no root. PATH is what the phone-backup app declares
        # plus cmp, which the suite itself compares with, so a tool the
        # script calls but the app does not declare fails here.
        # The suite starts the script with bash -e -u -o pipefail, the
        # options its app puts in front of it.
        phone-backup-selftest = pkgs.runCommand "phone-backup-selftest" { } ''
          export PATH="${pkgs.bash}/bin:${pkgs.coreutils}/bin:${pkgs.diffutils}/bin:${pkgs.findutils}/bin:${pkgs.gnugrep}/bin:${pkgs.gnused}/bin"
          scratch=$(mktemp -d)
          mkdir -p "$scratch/scripts"
          cp ${root}/scripts/phone-backup.sh "$scratch/scripts/phone-backup.sh"
          cp ${root}/scripts/test-phone-backup.sh "$scratch/scripts/test-phone-backup.sh"
          ${pkgs.bash}/bin/bash "$scratch/scripts/test-phone-backup.sh"
          touch $out
        '';

        # Pre-deploy §17 zombie-mount gate negative-path selftest
        # (2026-10-21 task §e.3): the gate BLOCKS deploys, so its FAIL
        # verdicts must be proven against fixtures, not trusted from a
        # green-path-only live probe. scripts/test-zombie-mount-gate.sh
        # carries the legs (zombie device → FAIL, dead real-IO → FAIL,
        # green controls, autofs filtering, wiring tripwire) — this check
        # wires it through nix so CI runs it (same staging doctrine as
        # pre-deploy-metrics-selftest: the lib resolves relative to the
        # test script's own path).
        zombie-mount-gate-selftest = pkgs.runCommand "zombie-mount-gate-selftest" { } ''
          scratch=$(mktemp -d)
          mkdir -p "$scratch/scripts/lib"
          cp ${root}/scripts/test-zombie-mount-gate.sh "$scratch/scripts/test-zombie-mount-gate.sh"
          cp ${root}/scripts/lib/zombie-mount-gate.sh "$scratch/scripts/lib/zombie-mount-gate.sh"
          cp ${root}/scripts/pre-deploy-check.sh "$scratch/scripts/pre-deploy-check.sh"
          ${pkgs.bash}/bin/bash "$scratch/scripts/test-zombie-mount-gate.sh"
          touch $out
        '';

        # sops pre-deploy gate fixture selftest (superb-v3 S-0002): the §19
        # gate's three legs (manifest sopsfile check via its checkPhase,
        # live-host-key recipient binding, decrypt smoke) plus the visible
        # sudo-skip degradation, driven through stub nix/ssh-to-age/sops/sudo
        # against the SAME repo gate script pre-deploy-check.sh execs.
        sops-predeploy-selftest = pkgs.runCommand "sops-predeploy-selftest" { } ''
          scratch=$(mktemp -d)
          mkdir -p "$scratch/scripts"
          cp ${root}/scripts/sops-predeploy-gate.sh "$scratch/scripts/sops-predeploy-gate.sh"
          cp ${root}/scripts/test-predeploy-sops.sh "$scratch/scripts/test-predeploy-sops.sh"
          ${pkgs.bash}/bin/bash "$scratch/scripts/test-predeploy-sops.sh"
          touch $out
        '';

        # dns-update.sh offline extraction/hash-lookup selftest (the
        # 2026-10-01 pin-extraction corruption class): proves the SHIPPED
        # extract_sb_pin + find_hash_line against fixtures. The --selftest
        # mode exits before the network/pin-advance path BY CONSTRUCTION
        # (selftest-modes-exit-first), so the check is hermetic. Wired with
        # the 2026-10-16 dns-blocklist drift-automation row: the nightly
        # dns-blocklist-drift.yml workflow runs the same script's
        # --selftest before its network pass.
        dns-update-selftest = pkgs.runCommand "dns-update-selftest" { } ''
          ${pkgs.bash}/bin/bash ${root}/scripts/dns-update.sh --selftest
          touch $out
        '';

        # llama-chat router catalogue assertion (2026-12-06): the post-deploy
        # battery's catalogue leg asserts that every preset section the RUNNING
        # unit names appears in /v1/models and that nothing is loaded at rest.
        # Fixture-pinned here because the battery runs once per deploy — a
        # verdict leg that is wrong reads as a green (or a red) nobody
        # questions. Nine catalogue legs, including the model-missing one that
        # no other check can see: the unit is healthy, /health answers, and
        # only the consumer naming that model fails. Eighteen more (2026-12-13)
        # pin the thinking-levels assertion: a crush model record's reasoning
        # levels must be ones the brain's chat template accepts, read from the
        # file the preset names (seven mutations of the reader proven red).
        # Eight more (2026-12-21) pin the projector assertion, which reads the
        # listing with jq and the model's directory with find: a model with a
        # projector beside its file must be listed with the "image" input
        # modality, and a verdict without jq says so.
        llama-chat-catalogue-selftest =
          pkgs.runCommand "llama-chat-catalogue-selftest"
            {
              nativeBuildInputs = [
                pkgs.bash
                pkgs.coreutils
                pkgs.findutils
                pkgs.gnugrep
                pkgs.gnused
                pkgs.jq
              ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/scripts/lib"
              cp ${root}/scripts/lib/llama-chat-catalogue.sh "$scratch/scripts/lib/llama-chat-catalogue.sh"
              cp ${root}/scripts/test-llama-chat-catalogue.sh "$scratch/scripts/test-llama-chat-catalogue.sh"
              TMPDIR="$scratch" ${pkgs.bash}/bin/bash "$scratch/scripts/test-llama-chat-catalogue.sh"
              touch $out
            '';

        # usb-flap-metrics collector fixture selftest (2026-10-24): state
        # resume, delta math, rolling-window pruning, threshold flip, and
        # the fail-closed probe, driven through a stub journalctl against
        # the SAME repo file the unit runs (never a grep of its own copy).
        usb-flap-metrics-selftest = pkgs.runCommand "usb-flap-metrics-selftest" { } ''
          scratch=$(mktemp -d)
          cp ${root}/scripts/usb-flap-collector.sh "$scratch/usb-flap-collector.sh"
          cp ${root}/scripts/test-usb-flap-collector.sh "$scratch/test-usb-flap-collector.sh"
          ${pkgs.bash}/bin/bash "$scratch/test-usb-flap-collector.sh"
          touch $out
        '';

        # transaction_open OPEN-path fixture (2026-10-17 TODO row: the
        # gauge's entire purpose is the mid-refusal emission, but only the
        # closed path was ever live-verified). Renders the REAL evo-x2
        # boot-metrics-emit script through eval and runs
        # scripts/test-boot-metrics-fixture.sh against stubbed
        # systemd-analyze/systemctl: refusing stub → transaction_open 1 +
        # uptime-vs-monotonic age (open leg), answering stub → 0/0 + phase
        # and total parses (closed leg), and the 2026-10-18 open_age_secs
        # function-stripped control (no textfile on exactly the boots the
        # gauge is for). Negative-proven by scripts/negative-test-lints.sh
        # CASES=bootmetrics (mutation legs trip the fixture's own nets).
        bootmetrics-openpath-selftest =
          let
            emitScript =
              inputs.self.nixosConfigurations.evo-x2.config.systemd.services.boot-metrics-emit.script;
          in
          pkgs.runCommand "bootmetrics-openpath-selftest"
            {
              nativeBuildInputs = [
                pkgs.bash
                pkgs.coreutils
                pkgs.gnugrep
                pkgs.gnused
                pkgs.gawk
              ];
              scriptFile = pkgs.writeText "boot-metrics-emit.sh" emitScript;
            }
            ''
              SCRIPT_PATH=$scriptFile ${pkgs.bash}/bin/bash ${root}/scripts/test-boot-metrics-fixture.sh
              touch $out
            '';

        # pocket-id mail send failures (2026-12-26): the collector against a
        # fake journalctl that answers with real-shaped Pocket ID 2.19.3
        # lines and honours --since.
        pocket-id-mail-failures-selftest = pkgs.runCommand "pocket-id-mail-failures-selftest" { } ''
          scratch=$(mktemp -d)
          cp ${root}/scripts/pocket-id-mail-failures-collector.sh "$scratch/pocket-id-mail-failures-collector.sh"
          cp ${root}/scripts/test-pocket-id-mail-failures-collector.sh "$scratch/test-pocket-id-mail-failures-collector.sh"
          ${pkgs.bash}/bin/bash "$scratch/test-pocket-id-mail-failures-collector.sh"
          touch $out
        '';

        # mail-relay-verdicts collector fixture selftest (2026-11-12, R5 of
        # the send-hardening residue plan): counters, rolling-window
        # pruning, rejection-class mapping, held-queue counting, resume
        # math, and the fail-closed scrape-error path, driven through stub
        # journalctl/postqueue against the SAME repo file the unit runs.
        mail-relay-verdicts-selftest = pkgs.runCommand "mail-relay-verdicts-selftest" { } ''
          scratch=$(mktemp -d)
          cp ${root}/scripts/mail-relay-verdicts-collector.sh "$scratch/mail-relay-verdicts-collector.sh"
          cp ${root}/scripts/test-mail-relay-verdicts-collector.sh "$scratch/test-mail-relay-verdicts-collector.sh"
          ${pkgs.bash}/bin/bash "$scratch/test-mail-relay-verdicts-collector.sh"
          touch $out
        '';

        # mail-relay canary (2026-12-26): the weekly canary script and the
        # gauge script the metrics collector calls, against fakes of curl
        # and journalctl that answer with real-shaped postfix lines.
        mail-relay-canary-selftest = pkgs.runCommand "mail-relay-canary-selftest" { } ''
          scratch=$(mktemp -d)
          cp ${root}/scripts/mail-relay-canary.sh "$scratch/mail-relay-canary.sh"
          cp ${root}/scripts/mail-relay-canary-metrics.sh "$scratch/mail-relay-canary-metrics.sh"
          cp ${root}/scripts/test-mail-relay-canary.sh "$scratch/test-mail-relay-canary.sh"
          ${pkgs.bash}/bin/bash "$scratch/test-mail-relay-canary.sh"
          touch $out
        '';

        # home-assistant location selftest (2026-12-16): the script that
        # writes the home location from three secret files into Home
        # Assistant's core config store. A fresh store, a merge that keeps
        # every other key, a placeholder that leaves the store alone, an
        # unchanged location that does not rewrite the file, an unreadable
        # store that fails, and no value in the script's output.
        home-assistant-location-selftest =
          pkgs.runCommand "home-assistant-location-selftest"
            {
              nativeBuildInputs = [ pkgs.python3 ];
              script = inputs.self.nixosConfigurations.evo-x2.config.services.home-assistant.locationScript;
            }
            ''
              set -x
              run() {
                home=$1
                shift
                mkdir -p "$home"
                ${pkgs.python3}/bin/python "$script" "$home" "$@" > "$home.out" 2>&1
              }
              secret() {
                printf '%s\n' "$1" > "$scratch/$2"
                echo "$scratch/$2"
              }
              scratch=$(mktemp -d)
              lat=$(secret 52.100000 lat)
              lon=$(secret 21.000000 lon)
              ele=$(secret 100 ele)

              run "$scratch/fresh" "$lat" "$lon" "$ele"
              grep -q "written to the core config store" "$scratch/fresh.out"
              test "$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["key"], d["version"], d["minor_version"], d["data"]["latitude"], d["data"]["longitude"], d["data"]["elevation"], sorted(d["data"]))' "$scratch/fresh/.storage/core.config")" = "core.config 1 3 52.1 21.0 100 ['elevation', 'latitude', 'longitude']"
              test "$(stat -c %a "$scratch/fresh/.storage/core.config")" = 600
              ! grep -q "52.1\|21.0" "$scratch/fresh.out"

              mkdir -p "$scratch/merge/.storage"
              printf '{"version": 1, "minor_version": 4, "key": "core.config", "data": {"latitude": 1.5, "longitude": 2.5, "elevation": 3, "radius": 100, "location_name": "Home", "time_zone": "Europe/Warsaw"}}' > "$scratch/merge/.storage/core.config"
              run "$scratch/merge" "$lat" "$lon" "$ele"
              test "$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["minor_version"], d["data"])' "$scratch/merge/.storage/core.config")" = "4 {'latitude': 52.1, 'longitude': 21.0, 'elevation': 100, 'radius': 100, 'location_name': 'Home', 'time_zone': 'Europe/Warsaw'}"

              placeholder=$(secret PLACEHOLDER placeholder)
              before=$(stat -c %Y "$scratch/merge/.storage/core.config")
              run "$scratch/merge" "$placeholder" "$lon" "$ele"
              grep -q "location not set" "$scratch/merge.out"
              test "$(stat -c %Y "$scratch/merge/.storage/core.config")" = "$before"
              out_of_range=$(secret 91.0 out_of_range)
              run "$scratch/merge" "$out_of_range" "$lon" "$ele"
              grep -q "location not set" "$scratch/merge.out"
              test "$(stat -c %Y "$scratch/merge/.storage/core.config")" = "$before"

              sleep 1
              run "$scratch/merge" "$lat" "$lon" "$ele"
              test -z "$(cat "$scratch/merge.out")"
              test "$(stat -c %Y "$scratch/merge/.storage/core.config")" = "$before"

              mkdir -p "$scratch/broken/.storage"
              printf 'not json' > "$scratch/broken/.storage/core.config"
              status=0
              run "$scratch/broken" "$lat" "$lon" "$ele" || status=$?
              test "$status" = 1
              grep -q "nothing was changed" "$scratch/broken.out"
              test "$(cat "$scratch/broken/.storage/core.config")" = "not json"

              touch $out
            '';

        # home-assistant labs selftest (2026-12-16): the script that merges
        # the Nix-declared labs preview features into Home Assistant's
        # core.labs store. A fresh store, a merge that keeps the owner's
        # own toggle (frontend.winter_mode), a merged store that is not
        # rewritten on the next run, and a broken store that fails without
        # changing anything.
        home-assistant-labs-selftest =
          pkgs.runCommand "home-assistant-labs-selftest"
            {
              nativeBuildInputs = [ pkgs.python3 ];
              script = inputs.self.nixosConfigurations.evo-x2.config.services.home-assistant.labsScript;
            }
            ''
              set -x
              scratch=$(mktemp -d)

              ${pkgs.python3}/bin/python "$script" "$scratch/fresh" > "$scratch/fresh.out" 2>&1
              grep -q "applied from Nix" "$scratch/fresh.out"
              test "$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["key"], d["version"], d["minor_version"], d["data"]["preview_feature_status"])' "$scratch/fresh/.storage/core.labs")" = "core.labs 1 1 [{'domain': 'zone', 'preview_feature': 'improved_presence_detection'}]"
              test "$(stat -c %a "$scratch/fresh/.storage/core.labs")" = 600

              mkdir -p "$scratch/merge/.storage"
              printf '{"version": 1, "minor_version": 1, "key": "core.labs", "data": {"preview_feature_status": [{"domain": "frontend", "preview_feature": "winter_mode"}]}}' > "$scratch/merge/.storage/core.labs"
              ${pkgs.python3}/bin/python "$script" "$scratch/merge" > "$scratch/merge.out" 2>&1
              test "$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["data"]["preview_feature_status"])' "$scratch/merge/.storage/core.labs")" = "[{'domain': 'frontend', 'preview_feature': 'winter_mode'}, {'domain': 'zone', 'preview_feature': 'improved_presence_detection'}]"

              sleep 1
              before=$(stat -c %Y "$scratch/merge/.storage/core.labs")
              ${pkgs.python3}/bin/python "$script" "$scratch/merge" > "$scratch/again.out" 2>&1
              test -z "$(cat "$scratch/again.out")"
              test "$(stat -c %Y "$scratch/merge/.storage/core.labs")" = "$before"

              mkdir -p "$scratch/broken/.storage"
              printf 'not json' > "$scratch/broken/.storage/core.labs"
              status=0
              ${pkgs.python3}/bin/python "$script" "$scratch/broken" > "$scratch/broken.out" 2>&1 || status=$?
              test "$status" = 1
              grep -q "nothing was changed" "$scratch/broken.out"
              test "$(cat "$scratch/broken/.storage/core.labs")" = "not json"

              touch $out
            '';

        # home-assistant airspace selftest (2026-12-21): the script that
        # merges the dashboard resources Nix registers into Home Assistant's
        # Lovelace resource store, and the config gate's word on the Airspace
        # dashboard. A fresh store, a merge that updates a declared resource
        # where it sits (its id stays, the owner's own entry stays), a merged
        # store that is not rewritten on the next run, a broken store that
        # fails without changing anything; and the gate's report naming the
        # Flightradar24 integration among the config flows it loaded and the
        # card, checked against the file that is served, among the custom
        # cards.
        home-assistant-airspace-selftest =
          let
            ha = inputs.self.nixosConfigurations.evo-x2.config.services.home-assistant;
            card = ha.airspace.cardPackage;
          in
          pkgs.runCommand "home-assistant-airspace-selftest"
            {
              nativeBuildInputs = [ pkgs.python3 ];
              script = ha.resourcesScript;
              report = "${ha.configCheck}/result.json";
              inherit card;
            }
            ''
              set -x
              scratch=$(mktemp -d)
              python=${pkgs.python3}/bin/python
              store=.storage/lovelace_resources

              "$python" "$script" "$scratch/fresh" > "$scratch/fresh.out" 2>&1
              grep -q "dashboard resources applied from Nix" "$scratch/fresh.out"
              test "$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["key"], d["version"], d["minor_version"], len(d["data"]["items"]), d["data"]["items"][0]["type"], sorted(d["data"]["items"][0]))' "$scratch/fresh/$store")" = "lovelace_resources 1 1 1 module ['id', 'type', 'url']"
              test "$(stat -c %a "$scratch/fresh/$store")" = 600
              url=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["data"]["items"][0]["url"])' "$scratch/fresh/$store")
              # The URL names the file under the linked directory and carries
              # the store hash of the package: /local is cached a month.
              test "$url" = "/local/community/airspace-3d-card/airspace-3d-card.js?${
                lib.substring 0 32 (baseNameOf card)
              }"
              test "$(python3 -c 'import json,sys; print(len(json.load(open(sys.argv[1]))["data"]["items"][0]["id"]))' "$scratch/fresh/$store")" = 32

              mkdir -p "$scratch/merge/.storage"
              printf '{"version": 1, "minor_version": 1, "key": "lovelace_resources", "data": {"items": [{"id": "owner", "url": "/local/community/other/card.js", "type": "module"}, {"id": "abc", "url": "/local/community/airspace-3d-card/airspace-3d-card.js?old", "type": "js"}]}}' > "$scratch/merge/$store"
              "$python" "$script" "$scratch/merge" > "$scratch/merge.out" 2>&1
              # The declared resource is updated in place: second, its id kept.
              test "$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1]))["data"]["items"]; print(d[0]["id"], d[1]["id"], d[1]["url"], d[1]["type"], len(d))' "$scratch/merge/$store")" = "owner abc $url module 2"

              sleep 1
              before=$(stat -c %Y "$scratch/merge/$store")
              "$python" "$script" "$scratch/merge" > "$scratch/again.out" 2>&1
              test -z "$(cat "$scratch/again.out")"
              test "$(stat -c %Y "$scratch/merge/$store")" = "$before"

              mkdir -p "$scratch/broken/.storage"
              printf 'not json' > "$scratch/broken/$store"
              status=0
              "$python" "$script" "$scratch/broken" > "$scratch/broken.out" 2>&1 || status=$?
              test "$status" = 1
              grep -q "nothing was changed" "$scratch/broken.out"
              test "$(cat "$scratch/broken/$store")" = "not json"

              # The gate's report: the integration loaded the way its config
              # flow loads it, and the card checked against the served file.
              test -f "${card}/airspace-3d-card.js"
              test "$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print("flightradar24" in d["config_flows"], d["custom_cards"])' "$report")" = "True [{'type': 'airspace-3d-card', 'file': '${card}/airspace-3d-card.js'}]"
              grep -q 'customElements.define("airspace-3d-card",' "${card}/airspace-3d-card.js"

              touch $out
            '';

        # home-assistant Grimmory selftest: the custom component package and
        # the script that seeds its config entry from the sops admin account.
        # Checks the manifest and files, that the config gate loaded the
        # config flow, and the script against a fake Grimmory API: fresh and
        # existing stores, idempotence, unreachable and refusing APIs, a
        # broken store, a missing or placeholder password, and that neither
        # the password nor a token is printed.
        home-assistant-grimmory-selftest =
          let
            ha = inputs.self.nixosConfigurations.evo-x2.config.services.home-assistant;
            component =
              lib.findFirst (candidate: builtins.pathExists "${candidate}/custom_components/grimmory")
                (throw "home-assistant-grimmory-selftest: grimmory is not among services.home-assistant.customComponents")
                ha.customComponents;
          in
          pkgs.runCommand "home-assistant-grimmory-selftest"
            {
              nativeBuildInputs = [ pkgs.python3 ];
              fixture = root + "/tests/fixtures/home-assistant-grimmory-entry-selftest.py";
              script = ha.grimmoryEntryScript;
              inherit component;
              report = "${ha.configCheck}/result.json";
            }
            ''
              python3 "$fixture" "$script" "$component" "$report"
              touch $out
            '';

        # home-assistant television selftest (2026-12-19): the step that pairs
        # the television with Home Assistant and seeds its config entry. The
        # television is a fake: three shell scripts stand in for ssh,
        # ssh-keyscan and ssh-keygen, so every leg runs without the machine.
        # Legs: a television that does not answer (nothing is seeded), the
        # first pairing (record written, entry added), a second run that
        # changes nothing, a new key (the entry carries it, Home Assistant
        # stopped and started around the write), a host key that is not the
        # tree's (nothing is sent), and a broken store (fails, changes nothing).
        home-assistant-television-selftest =
          pkgs.runCommand "home-assistant-television-selftest"
            {
              nativeBuildInputs = [ pkgs.python3 ];
              script = inputs.self.nixosConfigurations.evo-x2.config.services.home-assistant.televisionScript;
            }
            ''
              set -x
              scratch=$(mktemp -d)
              python=${pkgs.python3}/bin/python
              export fingerprint=SHA256:bWehjg10YQcr9GP8B0D+BosToOMXO83RYPOjtHpJIZc

              # The fake television: ssh answers what the pairing store would, the scan
              # shows any key, and keygen names the fingerprint the tree carries.
              mkdir -p "$scratch/bin" "$scratch/systemctl-dir"
              cat > "$scratch/bin/ssh-keyscan" <<'SCAN'
              #!/bin/sh
              echo "[192.168.1.10]:22 ssh-ed25519 AAAAFAKE"
              SCAN
              cat > "$scratch/bin/ssh-keygen" <<'KEYGEN'
              #!/bin/sh
              echo "256 $FINGERPRINT (ED25519)"
              KEYGEN
              cat > "$scratch/bin/ssh" <<'SSHBIN'
              #!/bin/sh
              printf '%s\n' "$@" >> "$LOG"
              case "$*" in
                */put*)
                  key=$(printf '%s' "$*" | sed -n 's/.*"clientKey": *"\([0-9a-f]*\)".*/\1/p')
                  printf '%s' "$key" > "$STATE/$key"
                  printf '{}\r\n{"returnValue":true,"results":[{"id":"X","rev":1}]}\r\nConnection to 192.168.1.10 closed.\r\n'
                  ;;
                */find*)
                  # One file per paired key, named after it: a store of several records.
                  results=""
                  for file in "$STATE"/*; do
                    if [ -e "$file" ]; then
                      results="$results{\"_id\":\"$(basename "$file")\",\"clientKey\":\"$(basename "$file")\"},"
                    fi
                  done
                  printf '\r\n{"returnValue":true,"results":[%s]}\r\n' "''${results%,}"
                  ;;
                */del*)
                  ids=$(printf '%s' "$*" | sed -n 's/.*"ids": *\[\([^]]*\)\].*/\1/p' | tr -d '"' | tr ',' ' ')
                  for id in $ids; do
                    unlink "$STATE/$id"
                  done
                  printf '{}\r\n{"returnValue":true,"results":[]}\r\n'
                  ;;
                *)
                  echo "unexpected" >&2
                  exit 1
                  ;;
              esac
              SSHBIN
              cat > "$scratch/systemctl-dir/systemctl" <<'SYSCTL'
              #!/bin/sh
              echo "systemctl $*" >> "$LOG"
              SYSCTL
              chmod +x "$scratch/bin/"* "$scratch/systemctl-dir/systemctl"
              mkdir -p "$scratch/state"
              export LOG="$scratch/ssh.log" STATE="$scratch/state"
              # The television's websocket (2026-12-20): the hello every client sends
              # first, answered like webOS 6.5.3 answers it, without a key.
              cat > "$scratch/fake-hello.py" <<'HELLO'
              import json, socket, struct, sys, threading

              def serve(connection):
                  try:
                      data = b""
                      while b"\r\n\r\n" not in data:
                          piece = connection.recv(4096)
                          if not piece:
                              return
                          data += piece
                      connection.sendall(b"HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n\r\n")
                      first = b""
                      while len(first) < 2:
                          first += connection.recv(2 - len(first))
                      remaining = (first[1] & 0x7F) + 4
                      while remaining > 0:
                          remaining -= len(connection.recv(remaining))
                      payload = json.dumps({"id": "hello", "type": "hello", "payload": {
                          "deviceOS": "webOS", "deviceOSReleaseVersion": "6.5.3", "deviceType": "tv",
                          "deviceUUID": "c8f34a2a-3221-1b64-16c3-8556b40ab54e"}}).encode()
                      # A frame of 126 bytes or more carries its length in two more bytes.
                      size = struct.pack("!H", len(payload)) if len(payload) >= 126 else b""
                      connection.sendall(bytes([0x81, 126 if size else len(payload)]) + size + payload)
                      connection.settimeout(5)
                      connection.recv(1024)
                  except OSError:
                      pass
                  finally:
                      connection.close()

              listener = socket.socket()
              listener.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
              listener.bind(("127.0.0.1", int(sys.argv[1])))
              listener.listen(8)
              while True:
                  connection, _ = listener.accept()
                  threading.Thread(target=serve, args=(connection,), daemon=True).start()
              HELLO
              hello_port=48300
              "$python" "$scratch/fake-hello.py" "$hello_port" &
              for attempt in $(seq 1 50); do
                if "$python" -c "import socket,sys; socket.create_connection(('127.0.0.1', int(sys.argv[1])), 1).close()" "$hello_port" 2>/dev/null; then
                  break
                fi
                sleep 0.1
              done

              # run <wanted exit code> <out file> <args of the step...>: runs the step and fails on another exit code.
              run() {
                want="$1"
                # Not `out`: that name is the store path of this build.
                outfile="$2"
                shift 2
                status=0
                # The extra arguments come last, so one of them can override a common one.
                PATH="$scratch/systemctl-dir:$PATH" FINGERPRINT="$fingerprint" \
                  "$python" "$script" --host 192.168.1.10 --identity /dev/null --fingerprint "$fingerprint" \
                    --title Television --permissions LAUNCH,CONTROL_AUDIO \
                    --ssh "$scratch/bin/ssh" --keyscan "$scratch/bin/ssh-keyscan" --keygen "$scratch/bin/ssh-keygen" \
                    --hello "127.0.0.1:$hello_port" \
                    "$@" > "$outfile" 2>&1 || status=$?
                if [ "$status" != "$want" ]; then
                  echo "exit $status, wanted $want"
                  cat "$outfile"
                  exit 1
                fi
              }

              # has <file> <text>: fails printing the file when the text is not in it.
              has() {
                if ! grep -qF -- "$2" "$1"; then
                  echo "missing in $1: $2"
                  cat "$1"
                  exit 1
                fi
              }

              # A television that does not answer.
              run 0 "$scratch/silent.out" "$scratch/silent" --keyscan ${pkgs.coreutils}/bin/false
              has "$scratch/silent.out" "no SSH answer from 192.168.1.10"
              test -e "$scratch/silent/television/client_key"
              test "$(stat -c %a "$scratch/silent/television/client_key")" = 600
              test ! -e "$scratch/silent/.storage/core.config_entries"

              # The first pairing.
              run 0 "$scratch/first.out" "$scratch/first"
              has "$scratch/first.out" "pairing record was written"
              has "$scratch/first.out" "config entry was added"
              has "$scratch/first.out" "the device id of the television was read"
              test "$(cat "$scratch/first/television/device_uuid")" = "c8f34a2a-3221-1b64-16c3-8556b40ab54e"
              key=$(cat "$scratch/first/television/client_key")
              test "''${#key}" = 32
              test "$(cat "$scratch/first/television/registered_key")" = "$key"
              test "$(stat -c %a "$scratch/first/.storage/core.config_entries")" = 600
              "$python" - "$scratch/first/.storage/core.config_entries" "$key" <<'CHECK'
              import json, sys
              document = json.load(open(sys.argv[1]))
              entries = [e for e in document["data"]["entries"] if e["domain"] == "webostv"]
              assert document["key"] == "core.config_entries"
              assert len(entries) == 1, entries
              entry = entries[0]
              assert entry["data"] == {"host": "192.168.1.10", "client_secret": sys.argv[2]}, entry
              assert entry["title"] == "Television" and entry["source"] == "user" and entry["disabled_by"] is None
              assert entry["unique_id"] == "c8f34a2a-3221-1b64-16c3-8556b40ab54e", entry["unique_id"]
              assert len(entry["entry_id"]) == 26 and entry["entry_id"].isalnum(), entry["entry_id"]
              CHECK
              grep -q -- "-a com.webos.service.secondscreen.gateway luna://com.palm.db/put" "$LOG"
              # The fake logs one argument per line: the options are each their own line.
              grep -q -x -- "StrictHostKeyChecking=yes" "$LOG"
              grep -q -x -- "BatchMode=yes" "$LOG"
              grep -q -x -- "-tt" "$LOG"
              grep -q -- "^UserKnownHostsFile=" "$LOG"

              # A second run changes nothing and says nothing.
              sleep 1
              before=$(stat -c %Y "$scratch/first/.storage/core.config_entries")
              : > "$LOG"
              run 0 "$scratch/again.out" "$scratch/first"
              test -z "$(cat "$scratch/again.out")"
              test "$(stat -c %Y "$scratch/first/.storage/core.config_entries")" = "$before"
              test ! -s "$LOG"

              # A new key: the entry carries it, and Home Assistant is stopped for the write and started after it.
              printf '%032x' 1234567 > "$scratch/first/television/client_key"
              : > "$LOG"
              run 0 "$scratch/newkey.out" "$scratch/first" --around-service home-assistant.service
              has "$scratch/newkey.out" "now carries the television's key"
              has "$scratch/newkey.out" "was stopped and started"
              test "$(grep -c '^systemctl stop home-assistant.service$' "$LOG")" = 1
              test "$(grep -c '^systemctl start home-assistant.service$' "$LOG")" = 1
              test "$(grep -n '^systemctl stop' "$LOG" | cut -d: -f1)" -lt "$(grep -n '^systemctl start' "$LOG" | cut -d: -f1)"
              newkey=$(cat "$scratch/first/television/client_key")
              grep -q "\"client_secret\": \"$newkey\"" "$scratch/first/.storage/core.config_entries"
              test "$(cat "$scratch/first/television/registered_key")" = "$newkey"

              # A host key that is not the tree's: nothing is sent.
              : > "$LOG"
              status=0
              FINGERPRINT=SHA256:another "$python" "$script" "$scratch/other" --host 192.168.1.10 --identity /dev/null \
                --fingerprint "$fingerprint" --title Television --permissions LAUNCH --ssh "$scratch/bin/ssh" \
                --keyscan "$scratch/bin/ssh-keyscan" --keygen "$scratch/bin/ssh-keygen" > "$scratch/other.out" 2>&1 || status=$?
              test "$status" = 0
              has "$scratch/other.out" "presents host key SHA256:another"
              test ! -s "$LOG"
              test ! -e "$scratch/other/.storage/core.config_entries"

              # A broken store fails without changing anything.
              mkdir -p "$scratch/broken/.storage" "$scratch/broken/television"
              printf 'not json' > "$scratch/broken/.storage/core.config_entries"
              printf '%032x' 7654321 > "$scratch/broken/television/client_key"
              cp "$scratch/broken/television/client_key" "$scratch/broken/television/registered_key"
              run 1 "$scratch/broken.out" "$scratch/broken"
              has "$scratch/broken.out" "nothing was changed"
              test "$(cat "$scratch/broken/.storage/core.config_entries")" = "not json"
              # An entry from before the step read the device id (the first live pairing,
              # 2026-12-19): the next run reads it, the entry carries it, Home Assistant is
              # stopped and started to load it.
              cp -r "$scratch/first" "$scratch/legacy"
              unlink "$scratch/legacy/television/device_uuid"
              "$python" - "$scratch/legacy/.storage/core.config_entries" <<'LEGACY'
              import json, sys
              path = sys.argv[1]
              document = json.load(open(path))
              for entry in document["data"]["entries"]:
                  entry["unique_id"] = None
              json.dump(document, open(path, "w"), indent=2)
              LEGACY
              : > "$LOG"
              run 0 "$scratch/legacy.out" "$scratch/legacy" --around-service home-assistant.service
              has "$scratch/legacy.out" "the device id of the television was read"
              has "$scratch/legacy.out" "the config entry now carries the television's device id"
              has "$scratch/legacy.out" "was stopped and started"
              test "$(cat "$scratch/legacy/television/device_uuid")" = "c8f34a2a-3221-1b64-16c3-8556b40ab54e"
              grep -q '"unique_id": "c8f34a2a-3221-1b64-16c3-8556b40ab54e"' "$scratch/legacy/.storage/core.config_entries"
              test "$(grep -c '^systemctl start home-assistant.service$' "$LOG")" = 1

              # A television whose websocket does not answer: the pairing goes ahead
              # without the device id, and the next run reads it.
              run 0 "$scratch/nohello.out" "$scratch/nohello" --hello 127.0.0.1:1
              has "$scratch/nohello.out" "pairing record was written"
              has "$scratch/nohello.out" "the device id of the television was not read"
              test ! -e "$scratch/nohello/television/device_uuid"
              grep -q '"unique_id": null' "$scratch/nohello/.storage/core.config_entries"
              run 0 "$scratch/nohello2.out" "$scratch/nohello" --around-service home-assistant.service
              has "$scratch/nohello2.out" "the device id of the television was read"
              has "$scratch/nohello2.out" "now carries the television's device id"

              # Starting over (2026-12-20, a key that a session printed): the record of
              # the old key is deleted on the television, a new key is made and paired, the
              # entry carries it, and Home Assistant is stopped before the deletion and
              # started after the write.
              oldkey=$(cat "$scratch/first/television/client_key")
              : > "$LOG"
              run 0 "$scratch/forget.out" "$scratch/first" --forget --around-service home-assistant.service
              has "$scratch/forget.out" "1 pairing record(s) of the old key were deleted from the television's store"
              has "$scratch/forget.out" "pairing record was written into the television's store"
              has "$scratch/forget.out" "the config entry now carries the television's key"
              has "$scratch/forget.out" "was stopped and started"
              newkey=$(cat "$scratch/first/television/client_key")
              test "''${#newkey}" = 32
              test "$newkey" != "$oldkey"
              test "$(cat "$scratch/first/television/registered_key")" = "$newkey"
              grep -q "\"client_secret\": \"$newkey\"" "$scratch/first/.storage/core.config_entries"
              grep -q -- "luna://com.palm.db/del" "$LOG"
              test "$(grep -c '^systemctl start home-assistant.service$' "$LOG")" = 1
              # The fake logs two lines per SSH call (the call and its answer): the first deletion.
              test "$(grep -n '^systemctl stop' "$LOG" | cut -d: -f1)" -lt "$(grep -n 'com.palm.db/del' "$LOG" | head -n 1 | cut -d: -f1)"
              test "$(grep -n 'com.palm.db/del' "$LOG" | head -n 1 | cut -d: -f1)" -lt "$(grep -n '^systemctl start' "$LOG" | cut -d: -f1)"

              # Starting over against a television that does not answer: nothing was
              # forgotten, the key stays, Home Assistant is not touched.
              : > "$LOG"
              run 0 "$scratch/forgetoff.out" "$scratch/first" --forget --around-service home-assistant.service --keyscan ${pkgs.coreutils}/bin/false
              has "$scratch/forgetoff.out" "nothing was forgotten and the key stays"
              test "$(cat "$scratch/first/television/client_key")" = "$newkey"
              test ! -s "$LOG"

              # The key directory is an argument (2026-12-21): with --state
              # the step keeps its files where it is told to, and nothing
              # under the config directory's own "television" (the browser
              # remote reads that same key). Without the argument they land
              # there, as before.
              mkdir -p "$scratch/elsewhere"
              run 0 "$scratch/state.out" "$scratch/stated" --state "$scratch/elsewhere"
              has "$scratch/state.out" "pairing record was written into the television's store"
              stated=$(cat "$scratch/elsewhere/client_key")
              test "''${#stated}" = 32
              test "$(cat "$scratch/elsewhere/registered_key")" = "$stated"
              test "$(cat "$scratch/elsewhere/device_uuid")" = "c8f34a2a-3221-1b64-16c3-8556b40ab54e"
              grep -q "\"client_secret\": \"$stated\"" "$scratch/stated/.storage/core.config_entries"
              test ! -e "$scratch/stated/television/client_key"
              run 0 "$scratch/default.out" "$scratch/plained"
              test -s "$scratch/plained/television/client_key"

              touch $out
            '';

        # television input client selftest (2026-12-21): the one-shot client
        # of the browser remote (home-assistant-television-browser) against
        # fake TLS televisions: the frames that reach the input socket, the
        # runs refused before any session, the missing and the foreign key,
        # a closed port, a bare socket path, a refused socket, the answered
        # ping, the register manifest, and the key in no output.
        home-assistant-television-input-selftest =
          pkgs.runCommand "home-assistant-television-input-selftest"
            {
              nativeBuildInputs = [
                pkgs.openssl
                pkgs.python3
              ];
              script =
                inputs.self.nixosConfigurations.evo-x2.config.services.home-assistant.televisionBrowserScript;
            }
            ''
              # The builder runs with errexit; the legs below expect runs that end with 1 and 2.
              set +e
              set -u
              python=${pkgs.python3}/bin/python
              scratch=$(mktemp -d)
              store="$scratch/store"
              mkdir -p "$store" "$store-bare" "$store-refuse"
              failed=0
              report="$scratch/report"

              check() { # <what> <ok: 0 or another status>
                if [ "$2" -eq 0 ]; then
                  echo "PASS $1" | tee -a "$report"
                else
                  echo "FAIL $1 (exit $2)" | tee -a "$report"
                  head -c 600 "$scratch/out" 2>/dev/null
                  failed=$((failed + 1))
                fi
              }

              # The certificate of the fake: made here, valid for two days, for an address
              # nobody resolves (the client verifies nothing).
              openssl req -x509 -newkey rsa:2048 -sha256 -days 2 -nodes -keyout "$scratch/key.pem" -out "$scratch/cert.pem" -subj "/CN=television.home.lan" 2> "$scratch/openssl.log"
              # Two pairing keys, both derived here: a fixture holds no literal a secret scan reads as a key.
              client_key=$(printf 'home assistant' | sha256sum | cut -c1-32)
              foreign_key=$(printf 'another client' | sha256sum | cut -c1-32)
              for directory in "$store" "$store-bare" "$store-refuse"; do
                printf '%s' "$client_key" > "$directory/client_key"
                printf '%s' "LAUNCH,CONTROL_MOUSE_AND_KEYBOARD" > "$directory/permissions"
              done
              : > "$scratch/all.out"

              # The fake television: the main socket answers hello, register and the input
              # socket request; every input socket pings the client first and logs each
              # frame line as "session N: <line>".
              cat > "$scratch/fake-television.py" <<'FAKE'
              """A stand-in for the television: the websocket a client registers on, and the input socket it is sent to.

              Usage: python fake-television.py <port> <certificate> <private key> <log directory>

              The pairing record is read from <log directory>/client_key and
              <log directory>/permissions (comma separated). Written there:
              main.log, one JSON message per line the client sent on the main socket;
              register.json, the last register; frames.log, one line per text frame of
              every input socket, each with its session number; pong.log, whether the
              client answered the ping the input socket starts with.
              """

              import json
              import os
              import socket
              import ssl
              import struct
              import sys
              import threading
              import time

              PORT = int(sys.argv[1])
              DIRECTORY = sys.argv[4]
              KEY = open(os.path.join(DIRECTORY, "client_key")).read().strip()
              PERMISSIONS = set(open(os.path.join(DIRECTORY, "permissions")).read().strip().split(","))
              LOCK = threading.Lock()
              SESSIONS = 0


              def note(name, entry, overwrite=False):
                  with LOCK:
                      with open(os.path.join(DIRECTORY, name), "w" if overwrite else "a") as handle:
                          handle.write((json.dumps(entry) if not isinstance(entry, str) else entry) + "\n")


              def recv(connection, count):
                  data = b""
                  while len(data) < count:
                      piece = connection.recv(count - len(data))
                      if not piece:
                          return None
                      data += piece
                  return data


              def read_frame(connection):
                  """(kind, payload) of the next frame, masked or not; (None, None) at its end."""
                  header = recv(connection, 2)
                  if header is None:
                      return None, None
                  first, second = header[0], header[1]
                  kind, length = first & 0x0F, second & 0x7F
                  if length == 126:
                      (length,) = struct.unpack("!H", recv(connection, 2))
                  elif length == 127:
                      (length,) = struct.unpack("!Q", recv(connection, 8))
                  mask = recv(connection, 4) if second & 0x80 else None
                  payload = recv(connection, length) or b""
                  if mask:
                      payload = bytes(byte ^ mask[index % 4] for index, byte in enumerate(payload))
                  return kind, payload


              def send_frame(connection, payload, kind):
                  length = len(payload)
                  if length < 126:
                      header = bytes([0x80 | kind, length])
                  elif length < 65536:
                      header = bytes([0x80 | kind, 126]) + struct.pack("!H", length)
                  else:
                      header = bytes([0x80 | kind, 127]) + struct.pack("!Q", length)
                  connection.sendall(header + payload)


              def handshake(connection):
                  """The path of the request, or None: the handshake must be a websocket one."""
                  data = b""
                  while b"\r\n\r\n" not in data:
                      piece = connection.recv(4096)
                      if not piece:
                          return None
                      data += piece
                  lowered = data.lower()
                  for needed in (b"upgrade: websocket", b"connection: upgrade", b"sec-websocket-key:", b"sec-websocket-version: 13"):
                      if needed not in lowered:
                          note("handshake.log", "a request without " + needed.decode())
                          return None
                  connection.sendall(b"HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n\r\n")
                  return data.split(b"\r\n", 1)[0].decode().split(" ")[1]


              def main_socket(connection, path, session):
                  note("main.log", {"session": session, "path": path})
                  while True:
                      kind, payload = read_frame(connection)
                      if kind is None or kind == 8:
                          break
                      if kind == 9:
                          send_frame(connection, payload, 0xA)
                          continue
                      if kind != 1:
                          continue
                      message = json.loads(payload)
                      note("main.log", message)
                      identifier = message.get("id")
                      if message.get("type") == "hello":
                          reply = {"id": identifier, "type": "hello", "payload": {"deviceOS": "webOS", "deviceOSReleaseVersion": "6.5.3", "deviceType": "tv", "deviceUUID": "c8f34a2a-3221-1b64-16c3-8556b40ab54e"}}
                      elif message.get("type") == "register":
                          body = message.get("payload") or {}
                          note("register.json", body, overwrite=True)
                          asked = set((body.get("manifest") or {}).get("permissions") or [])
                          if body.get("client-key") == KEY and asked <= PERMISSIONS:
                              reply = {"id": identifier, "type": "registered", "payload": {"pairingType": "PROMPT", "client-key": KEY}}
                          else:
                              reply = {"type": "error", "id": identifier, "error": "unpaired"}
                      elif message.get("type") == "request":
                          if str(message.get("uri", "")).endswith("getPointerInputSocket"):
                              if os.environ.get("REFUSE_SOCKET"):
                                  # What the set answers a register manifest that asked for
                                  # fewer permissions than the pairing record holds.
                                  reply = {"type": "response", "id": identifier, "error": os.environ["REFUSE_SOCKET"]}
                              else:
                                  resource = "/resources/53ac325973e0da6d114b6ad01ddb25ad568d6c9e/netinput.pointer.sock"
                                  path = resource if os.environ.get("BARE_SOCKET_PATH") else "wss://127.0.0.1:" + str(PORT) + resource
                                  reply = {"type": "response", "id": identifier, "payload": {"socketPath": path, "returnValue": True}}
                          else:
                              reply = {"type": "response", "id": identifier, "payload": {"returnValue": True}}
                      else:
                          reply = {"type": "response", "id": identifier, "payload": {}}
                      send_frame(connection, json.dumps(reply).encode(), 1)


              def input_socket(connection, number):
                  # The television keeps its sockets with a ping: the client must answer it with a pong before it closes.
                  send_frame(connection, b"keepalive", 9)
                  answered = False
                  while True:
                      kind, payload = read_frame(connection)
                      if kind is None or kind == 8:
                          break
                      if kind == 0xA:
                          answered = payload == b"keepalive"
                      elif kind == 1:
                          for line in payload.decode().split("\n"):
                              if line:
                                  note("frames.log", "session " + str(number) + ": " + line)
                  note("pong.log", {"session": number, "answered": answered, "closed": kind == 8})


              def serve(raw):
                  global SESSIONS
                  try:
                      connection = CONTEXT.wrap_socket(raw, server_side=True)
                      connection.settimeout(20)
                      path = handshake(connection)
                      if path is None:
                          connection.close()
                          return
                      with LOCK:
                          SESSIONS += 1
                          number = SESSIONS
                      note("connections.log", {"number": number, "path": path})
                      if path.startswith("/resources/"):
                          input_socket(connection, number)
                      else:
                          main_socket(connection, path, number)
                      connection.close()
                  except (OSError, ValueError) as error:
                      note("errors.log", repr(error))


              CONTEXT = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
              CONTEXT.load_cert_chain(sys.argv[2], sys.argv[3])
              LISTENER = socket.socket()
              LISTENER.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
              LISTENER.bind(("127.0.0.1", PORT))
              LISTENER.listen(8)
              while True:
                  accepted, _ = LISTENER.accept()
                  threading.Thread(target=serve, args=(accepted,), daemon=True).start()
              FAKE
              free_port() {
                "$python" -c "import socket; s = socket.socket(); s.bind(('127.0.0.1', 0)); print(s.getsockname()[1])"
              }
              wait_port() {
                for attempt in $(seq 1 100); do
                  if "$python" -c "import socket, sys; socket.create_connection(('127.0.0.1', int(sys.argv[1])), 1).close()" "$1" 2>/dev/null; then
                    return 0
                  fi
                  sleep 0.1
                done
                return 1
              }
              # Three fakes: one as the set is, one that names a bare input path, one that
              # refuses the input socket (the environment is read by the fake at its start).
              port=$(free_port)
              "$python" "$scratch/fake-television.py" "$port" "$scratch/cert.pem" "$scratch/key.pem" "$store" &
              fake=$!
              port_bare=$(free_port)
              BARE_SOCKET_PATH=1 "$python" "$scratch/fake-television.py" "$port_bare" "$scratch/cert.pem" "$scratch/key.pem" "$store-bare" &
              fake_bare=$!
              port_refuse=$(free_port)
              REFUSE_SOCKET="401 insufficient permissions" "$python" "$scratch/fake-television.py" "$port_refuse" "$scratch/cert.pem" "$scratch/key.pem" "$store-refuse" &
              fake_refuse=$!
              wait_port "$port"
              check "the fake answers on its port" $?
              wait_port "$port_bare"
              check "the fake with the bare path answers on its port" $?
              wait_port "$port_refuse"
              check "the refusing fake answers on its port" $?

              client() { # <key file> <port> <command and values...>: the run's exit is status, its words in out
                key_file=$1
                address=$2
                shift 2
                "$python" "$script" --key "$key_file" --address "127.0.0.1:$address" --permissions LAUNCH,CONTROL_MOUSE_AND_KEYBOARD "$@" > "$scratch/out" 2>&1
                status=$?
                cat "$scratch/out" >> "$scratch/all.out"
              }

              want() { # <wanted exit> <what>
                check "$2" $(( status == $1 ? 0 : status ))
              }

              client "$store/client_key" "$port" move 10 0 3
              want 0 "three moves leave with exit 0"
              client "$store/client_key" "$port" scroll 0 -10 2
              want 0 "two scroll frames leave with exit 0"
              client "$store/client_key" "$port" click
              want 0 "one click leaves with exit 0"
              client "$store/client_key" "$port" click 3
              want 0 "three clicks leave with exit 0"
              client "$store/client_key" "$port" move -10 -10
              want 0 "a diagonal move leaves with exit 0"

              [ "$(grep -c ': type:move$' "$store/frames.log")" -eq 4 ]
              check "four move frames reached the socket (3 + 1)" $?
              [ "$(grep -c ': type:scroll$' "$store/frames.log")" -eq 2 ]
              check "two scroll frames reached the socket" $?
              [ "$(grep -c ': type:click$' "$store/frames.log")" -eq 4 ]
              check "four click frames reached the socket (1 + 3)" $?
              [ "$(grep -A2 ': type:scroll$' "$store/frames.log" | grep -c ': dy:-10$')" -eq 2 ]
              check "every scroll frame carries its negative dy" $?
              [ "$(grep -c ': down:0$' "$store/frames.log")" -eq 4 ]
              check "every move frame carries down:0" $?
              [ "$(grep -c ': dx:-10$' "$store/frames.log")" -eq 1 ]
              check "the diagonal moved left" $?
              [ "$(grep -c ': dy:-10$' "$store/frames.log")" -eq 3 ]
              check "the diagonal moved up (two scroll frames, one move)" $?

              before=$(wc -l < "$store/connections.log")
              client "$store/client_key" "$port" move 50 0
              want 2 "a value of 50 is refused (exit 2)"
              client "$store/client_key" "$port" move 0 0
              want 2 "no movement is refused (exit 2)"
              client "$store/client_key" "$port" scroll 0 0
              want 2 "a scroll of nothing is refused (exit 2)"
              client "$store/client_key" "$port" move abc 0
              want 2 "a word is refused (exit 2)"
              client "$store/client_key" "$port" click 41
              want 2 "41 times is refused (exit 2)"
              client "$store/client_key" "$port" move 10
              want 2 "one value is refused (exit 2)"
              [ "$(wc -l < "$store/connections.log")" -eq "$before" ]
              check "a refused run opens no session" $?

              client "$scratch/missing" "$port" move 1 0
              want 1 "a missing key file leaves with exit 1"
              grep -q "not paired" "$scratch/out"
              check "the missing key names the pairing" $?
              printf '%s' "$foreign_key" > "$store/other_key"
              client "$store/other_key" "$port" move 1 0
              want 1 "a foreign key leaves with exit 1"
              grep -q "refused" "$scratch/out"
              check "the foreign key is refused" $?
              closed=$(free_port)
              client "$store/client_key" "$closed" move 1 0
              want 1 "a closed port leaves with exit 1"
              grep -q "does not answer" "$scratch/out"
              check "the closed port is named" $?

              client "$store/client_key" "$port_bare" move 1 0
              want 0 "a bare socket path works"
              [ "$(grep -c ': type:move$' "$store-bare/frames.log")" -eq 1 ]
              check "the frame went through the bare path" $?

              client "$store/client_key" "$port_refuse" move 1 0
              want 1 "a refused input socket leaves with exit 1"
              grep -q "insufficient permissions" "$scratch/out"
              check "the refusal carries the television's reason" $?
              grep -q "permissions" "$scratch/out"
              check "the refusal names its remedy" $?
              [ ! -e "$store-refuse/frames.log" ]
              check "a refused run sends no frame" $?

              [ "$(grep -c '"answered": true' "$store/pong.log")" -eq 5 ]
              check "every input session answered the set's ping (5)" $?
              [ "$(grep -c '"closed": true' "$store/pong.log")" -eq 5 ]
              check "every input session closed its socket (5)" $?
              [ "$(grep -c '"answered": true' "$store-bare/pong.log")" -eq 1 ]
              check "the session of the bare path answered the ping too" $?
              grep -q "$client_key" "$scratch/all.out"
              check "the pairing key is in no output of the client" $(( $? == 1 ? 0 : 1 ))
              grep -q "$foreign_key" "$scratch/all.out"
              check "the foreign key is in no output of the client" $(( $? == 1 ? 0 : 1 ))

              "$python" - "$store/register.json" <<'REGISTER'
              import json, sys

              manifest = json.load(open(sys.argv[1]))["manifest"]
              assert manifest["permissions"] == ["CONTROL_MOUSE_AND_KEYBOARD", "LAUNCH"], manifest["permissions"]
              assert manifest["signed"]["appId"] == "io.homeassistant", manifest["signed"]
              REGISTER
              check "the register names Home Assistant's manifest, its permissions sorted" $?

              kill "$fake" "$fake_bare" "$fake_refuse" 2>/dev/null
              wait "$fake" "$fake_bare" "$fake_refuse" 2>/dev/null
              if [ "$failed" -ne 0 ]; then
                echo "$failed check(s) failed; the fakes' logs are under $scratch" | tee -a "$report"
                mkdir -p "$out"
                cp "$store"/*.log "$store-bare"/*.log "$scratch/all.out" "$out"/ 2>/dev/null
                exit 1
              fi
              touch "$out"
            '';

        # home-assistant zones selftest (2026-12-17): the script that
        # writes the sops-declared GPS zones into Home Assistant's zone
        # store. A fresh store, a merge that keeps a zone the owner made
        # in the interface, an update in place by id, a second run that
        # does not rewrite, and the tolerance paths (placeholder secret,
        # a zone out of range, a broken store) that change nothing.
        home-assistant-zones-selftest =
          pkgs.runCommand "home-assistant-zones-selftest"
            {
              nativeBuildInputs = [ pkgs.python3 ];
              script = inputs.self.nixosConfigurations.evo-x2.config.services.home-assistant.zonesScript;
            }
            ''
              set -x
              scratch=$(mktemp -d)
              printf '%s' '[{"id":"gym","name":"Gym","latitude":52.1,"longitude":21.0,"radius":15.0,"icon":"mdi:dumbbell","passive":false},{"id":"market","name":"Market","latitude":52.2,"longitude":21.1,"radius":100}]' > "$scratch/zones.json"

              ${pkgs.python3}/bin/python "$script" "$scratch/fresh" "$scratch/zones.json" > "$scratch/fresh.out" 2>&1
              grep -q "GPS zones written" "$scratch/fresh.out"
              test "$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); items=d["data"]["items"]; print(d["key"], d["version"], d["minor_version"], [i["id"] for i in items], items[0]["radius"], items[1]["radius"], items[0]["icon"])' "$scratch/fresh/.storage/zone")" = "zone 1 1 ['gym', 'market'] 15.0 100.0 mdi:dumbbell"
              test "$(stat -c %a "$scratch/fresh/.storage/zone")" = 600
              ! grep -q "52.1\|21.0\|52.2" "$scratch/fresh.out"

              mkdir -p "$scratch/merge/.storage"
              printf '%s' '{"version": 1, "minor_version": 1, "key": "zone", "data": {"items": [{"id":"cafe","name":"Cafe","latitude":52.3,"longitude":21.2,"radius":50,"icon":"mdi:coffee","passive":false},{"id":"gym","name":"Gym","latitude":1.5,"longitude":2.5,"radius":20,"icon":"mdi:dumbbell","passive":false}]}}' > "$scratch/merge/.storage/zone"
              ${pkgs.python3}/bin/python "$script" "$scratch/merge" "$scratch/zones.json" > "$scratch/merge.out" 2>&1
              grep -q "GPS zones written" "$scratch/merge.out"
              test "$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); items=d["data"]["items"]; print([i["id"] for i in items], items[0]["name"], items[1]["radius"], items[2]["name"])' "$scratch/merge/.storage/zone")" = "['cafe', 'gym', 'market'] Cafe 15.0 Market"

              sleep 1
              before=$(stat -c %Y "$scratch/merge/.storage/zone")
              ${pkgs.python3}/bin/python "$script" "$scratch/merge" "$scratch/zones.json" > "$scratch/again.out" 2>&1
              test -z "$(cat "$scratch/again.out")"
              test "$(stat -c %Y "$scratch/merge/.storage/zone")" = "$before"

              printf 'PLACEHOLDER\n' > "$scratch/placeholder.json"
              ${pkgs.python3}/bin/python "$script" "$scratch/merge" "$scratch/placeholder.json" > "$scratch/placeholder.out" 2>&1
              grep -q "zones not set" "$scratch/placeholder.out"
              test "$(stat -c %Y "$scratch/merge/.storage/zone")" = "$before"

              printf '%s' '[{"id":"bad","name":"Bad","latitude":91.0,"longitude":21.0}]' > "$scratch/out-of-range.json"
              ${pkgs.python3}/bin/python "$script" "$scratch/merge" "$scratch/out-of-range.json" > "$scratch/range.out" 2>&1
              grep -q "zones not set" "$scratch/range.out"
              test "$(stat -c %Y "$scratch/merge/.storage/zone")" = "$before"

              printf 'not json' > "$scratch/not-json.json"
              ${pkgs.python3}/bin/python "$script" "$scratch/merge" "$scratch/not-json.json" > "$scratch/notjson.out" 2>&1
              grep -q "zones not set" "$scratch/notjson.out"
              test "$(stat -c %Y "$scratch/merge/.storage/zone")" = "$before"

              mkdir -p "$scratch/broken/.storage"
              printf 'not json' > "$scratch/broken/.storage/zone"
              status=0
              ${pkgs.python3}/bin/python "$script" "$scratch/broken" "$scratch/zones.json" > "$scratch/broken.out" 2>&1 || status=$?
              test "$status" = 1
              grep -q "nothing was changed" "$scratch/broken.out"
              test "$(cat "$scratch/broken/.storage/zone")" = "not json"

              touch $out
            '';

        # home-assistant overview selftest (2026-12-17): the script that
        # merges the Nix-declared tiles and shortcuts into the frontend's
        # settings store. A fresh store, a merge that keeps the owner's own
        # tile and shortcuts and carries a declared shortcut's label where
        # it sits, a merged store that is not rewritten on the next run, and
        # a broken store that fails without changing anything. The expected
        # tiles and shortcuts are read from the fresh store, so the test
        # holds for any declaration.
        home-assistant-overview-selftest =
          pkgs.runCommand "home-assistant-overview-selftest"
            {
              nativeBuildInputs = [ pkgs.python3 ];
              script = inputs.self.nixosConfigurations.evo-x2.config.services.home-assistant.overviewScript;
            }
            ''
              set -x
              scratch=$(mktemp -d)

              ${pkgs.python3}/bin/python "$script" "$scratch/fresh" > "$scratch/fresh.out" 2>&1
              grep -q "Overview applied from Nix" "$scratch/fresh.out"
              test "$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); h=d["data"]["home"]; print(d["key"], d["version"], d["minor_version"], h["favorite_entities"][0], all(isinstance(e, str) for e in h["favorite_entities"]), all(s["type"] == "custom" for s in h["shortcuts"]))' "$scratch/fresh/.storage/frontend.system_data")" = "frontend.system_data 1 1 sensor.metered_plug_power True True"
              test "$(stat -c %a "$scratch/fresh/.storage/frontend.system_data")" = 600

              mkdir -p "$scratch/merge/.storage"
              printf '%s' '{"version": 1, "minor_version": 1, "key": "frontend.system_data", "data": {"core": {"default_panel": "home"}, "home": {"welcome_banner_dismissed": true, "favorite_entities": ["person.lars", "sensor.body_weight", "sensor.metered_plug_power"], "shortcuts": [{"type": "summary", "key": "media_players"}, {"type": "summary", "key": "maintenance", "hidden": true}, {"type": "custom", "path": "/energy-cost", "label": "OLD LABEL", "icon": "mdi:x"}, {"type": "custom", "path": "/owner"}]}}}' > "$scratch/merge/.storage/frontend.system_data"
              ${pkgs.python3}/bin/python "$script" "$scratch/merge" > "$scratch/merge.out" 2>&1
              grep -q "Overview applied from Nix" "$scratch/merge.out"
              test "$(python3 -c '
              import json, sys
              fresh = json.load(open(sys.argv[1]))["data"]["home"]
              document = json.load(open(sys.argv[2]))
              home = document["data"]["home"]
              tiles = fresh["favorite_entities"]
              customs = [s for s in fresh["shortcuts"] if s["type"] == "custom"]
              declared = [s for s in customs if s["path"] == "/energy-cost"][0]
              others = [s for s in customs if s["path"] != "/energy-cost"]
              kept = [{"type": "summary", "key": "media_players"}, {"type": "summary", "key": "maintenance", "hidden": True}, declared, {"type": "custom", "path": "/owner"}]
              print(list(document["data"]) == ["core", "home"], home["welcome_banner_dismissed"] is True, home["favorite_entities"] == tiles + ["person.lars"], home["shortcuts"][:4] == kept, home["shortcuts"][4:] == others, declared["label"] == "Energy cost", declared["icon"] == "mdi:cash", declared["color"] == "amber")
              ' "$scratch/fresh/.storage/frontend.system_data" "$scratch/merge/.storage/frontend.system_data")" = "True True True True True True True True"

              sleep 1
              before=$(stat -c %Y "$scratch/merge/.storage/frontend.system_data")
              ${pkgs.python3}/bin/python "$script" "$scratch/merge" > "$scratch/again.out" 2>&1
              test -z "$(cat "$scratch/again.out")"
              test "$(stat -c %Y "$scratch/merge/.storage/frontend.system_data")" = "$before"

              mkdir -p "$scratch/broken/.storage"
              printf 'not json' > "$scratch/broken/.storage/frontend.system_data"
              status=0
              ${pkgs.python3}/bin/python "$script" "$scratch/broken" > "$scratch/broken.out" 2>&1 || status=$?
              test "$status" = 1
              grep -q "nothing was changed" "$scratch/broken.out"
              test "$(cat "$scratch/broken/.storage/frontend.system_data")" = "not json"

              touch $out
            '';

        # home-assistant overview labels selftest (2026-12-17): the script
        # that sets the Nix-declared names and icons in the entity registry.
        # No registry yet (a rebuilt instance at its first start) is no
        # error, a registry gets the declared names and icons and nothing
        # else (the owner's tile, an entity named by its device, a field
        # Nix does not declare), an entity that is not registered is named
        # in the journal, a registry already carrying the labels is not
        # rewritten, and a broken registry fails without changing anything.
        home-assistant-overview-labels-selftest =
          pkgs.runCommand "home-assistant-overview-labels-selftest"
            {
              nativeBuildInputs = [ pkgs.python3 ];
              script = inputs.self.nixosConfigurations.evo-x2.config.services.home-assistant.overviewLabelsScript;
            }
            ''
              set -x
              scratch=$(mktemp -d)

              ${pkgs.python3}/bin/python "$script" "$scratch/fresh" > "$scratch/fresh.out" 2>&1
              test -z "$(ls "$scratch/fresh")"
              grep -q "no entity registry yet" "$scratch/fresh.out"

              mkdir -p "$scratch/merge/.storage"
              printf '%s' '{"version": 1, "minor_version": 24, "key": "core.entity_registry", "data": {"entities": [
                {"entity_id": "sensor.metered_plug_power", "name": null, "icon": "mdi:owner-icon", "has_entity_name": false, "device_id": null, "original_name": "Metered plug power", "platform": "template"},
                {"entity_id": "sensor.metered_plug_cost_today", "name": "Changed in the interface", "icon": null, "has_entity_name": false, "device_id": null},
                {"entity_id": "sensor.metered_plug_cost_this_month", "name": "Named by its device", "icon": null, "has_entity_name": true, "device_id": "5a0b0683"},
                {"entity_id": "media_player.nestaudio6203", "name": null, "icon": null, "has_entity_name": true, "device_id": "5a0b0683", "original_name": null},
                {"entity_id": "person.lars", "name": "The owner", "icon": "mdi:human", "has_entity_name": false, "device_id": null}
              ]}}' > "$scratch/merge/.storage/core.entity_registry"
              ${pkgs.python3}/bin/python "$script" "$scratch/merge" > "$scratch/merge.out" 2>&1
              grep -q "Overview labels applied from Nix: sensor.metered_plug_power, sensor.metered_plug_cost_today" "$scratch/merge.out"
              # Named in the journal: the declared entities the registry lacks, and
              # the one a declared label cannot reach because a device names it.
              grep "not applied to an entity not registered yet" "$scratch/merge.out" > "$scratch/missing.out"
              grep -q "sensor.body_weight" "$scratch/missing.out"
              grep -q "script.announce" "$scratch/missing.out"
              grep -q "not applied to an entity named by its device: sensor.metered_plug_cost_this_month" "$scratch/merge.out"
              ! grep -q "sensor.metered_plug_power" "$scratch/missing.out"
              test "$(python3 -c '
              import json, sys
              document = json.load(open(sys.argv[1]))
              entities = {e["entity_id"]: e for e in document["data"]["entities"]}
              power, today, month = entities["sensor.metered_plug_power"], entities["sensor.metered_plug_cost_today"], entities["sensor.metered_plug_cost_this_month"]
              speaker, owner = entities["media_player.nestaudio6203"], entities["person.lars"]
              print(document["version"], document["minor_version"], document["key"], len(entities), power["name"], power["icon"], power["original_name"], today["name"], today["icon"], month["name"], month["icon"], speaker["name"], speaker["has_entity_name"], owner["name"], owner["icon"])
              ' "$scratch/merge/.storage/core.entity_registry")" = "1 24 core.entity_registry 5 Metered power mdi:owner-icon Metered plug power Cost today mdi:cash Named by its device None None True The owner mdi:human"
              test "$(stat -c %a "$scratch/merge/.storage/core.entity_registry")" = 600

              sleep 1
              before=$(stat -c %Y "$scratch/merge/.storage/core.entity_registry")
              ${pkgs.python3}/bin/python "$script" "$scratch/merge" > "$scratch/again.out" 2>&1
              ! grep -q "applied from Nix" "$scratch/again.out"
              test "$(stat -c %Y "$scratch/merge/.storage/core.entity_registry")" = "$before"

              mkdir -p "$scratch/broken/.storage"
              printf '%s' '{"version": 1, "minor_version": 24, "key": "core.entity_registry", "data": {"entities": {"not": "a list"}}}' > "$scratch/broken/.storage/core.entity_registry"
              status=0
              ${pkgs.python3}/bin/python "$script" "$scratch/broken" > "$scratch/broken.out" 2>&1 || status=$?
              test "$status" = 1
              grep -q "nothing was changed" "$scratch/broken.out"
              grep -q "not a list of registry entries" "$scratch/broken.out"

              touch $out
            '';

        # io-writer-attribution fixture selftest (2026-10-28, stability
        # plan M9/F37): replay-mode delta math, ranking, threshold
        # filter, vanished-cgroup tolerance, and the no-argv output
        # contract — the tool that must name storm drivers in one pass
        # (the 2026-10-28 storm: cgroup view caught tq-agent-pool
        # +162GB/10min that the uid-1000 /proc view was blind to).
        io-writer-attribution-selftest =
          pkgs.runCommand "io-writer-attribution-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                ripgrep
              ];
            }
            ''
              scratch=$(mktemp -d)
              cp ${root}/scripts/io-writer-attribution.sh "$scratch/io-writer-attribution.sh"
              cp ${root}/scripts/test-io-writer-attribution.sh "$scratch/test-io-writer-attribution.sh"
              ${pkgs.bash}/bin/bash "$scratch/test-io-writer-attribution.sh"
              touch $out
            '';

        # nix admission gate fixture selftest (2026-10-28, stability plan
        # M3/F17): trip-recent + PSI-band refusals, calm/force/ungated
        # passthroughs, the audit-log contract (subcommand only — argv can
        # carry secrets), and the unresolvable-real-nix fail-closed path.
        # The real nix is stubbed: the test never builds anything.
        nix-admission-gate-selftest =
          pkgs.runCommand "nix-admission-gate-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                ripgrep
              ];
            }
            ''
              scratch=$(mktemp -d)
              cp ${root}/scripts/nix-admission-gate.sh "$scratch/nix-admission-gate.sh"
              cp ${root}/scripts/test-nix-admission-gate.sh "$scratch/test-nix-admission-gate.sh"
              ${pkgs.bash}/bin/bash "$scratch/test-nix-admission-gate.sh"
              touch $out
            '';

        # subvol backup freshness collector selftest (2026-11-29): the
        # partial-receive phantom. `btrfs receive` writes into the FINAL
        # subvolume name, so mtime + entry count alone read an in-flight
        # backup as fresh (live 2026-11-29: projects fresh=1 mid-stream).
        # The fixture stubs `btrfs property get ... ro` through a sidecar
        # and pins: complete-only selection, partial counted not described,
        # stale-complete age honesty, the content floor, the fail-closed
        # missing target, and the usage contract.
        subvol-backup-freshness-selftest =
          pkgs.runCommand "subvol-backup-freshness-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                gnugrep
              ];
            }
            ''
              scratch=$(mktemp -d)
              cp ${root}/scripts/subvol-backup-freshness.sh "$scratch/subvol-backup-freshness.sh"
              cp ${root}/scripts/test-subvol-backup-freshness.sh "$scratch/test-subvol-backup-freshness.sh"
              ${pkgs.bash}/bin/bash "$scratch/test-subvol-backup-freshness.sh"
              touch $out
            '';

        # crash-triage fixture selftest (2026-10-28, stability plan
        # M10/F39): stub-journalctl world encoding the double-crash night
        # — reset-reason attribution to the NEXT boot, full-count
        # censuses (the F35 anti-truncation rule), discriminator branch
        # proposals, un-evidenced-crashed-boot sweep, vacuum clock, and
        # since 2026-11-26 the kdump= verdict per boot (EFI-pstore records
        # of the next boot, decoded by the shared pstore library).  Since
        # freeze #68 (2026-12-02) also: the kdump capture boot detected
        # from elfcorehdr= on its own kernel command line (end-kind
        # [capture-boot], never a second crash), the dump= census over
        # CRASH_DIR (saved / deadman / emergency / no-capture-boot inside
        # the capture boot's window), and the +2 kdump= fallback when
        # only the boot after the capture boot holds the pstore dump.
        crash-triage-selftest =
          pkgs.runCommand "crash-triage-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                ripgrep
                gawk
              ];
            }
            ''
              scratch=$(mktemp -d)
              cp ${root}/scripts/crash-triage.sh "$scratch/crash-triage.sh"
              cp ${root}/scripts/test-crash-triage.sh "$scratch/test-crash-triage.sh"
              # crash-triage sources the EFI-pstore decoder from lib/ next
              # to itself; without it every run dies "missing pstore decoder".
              mkdir -p "$scratch/lib"
              cp ${root}/scripts/lib/pstore-records.sh "$scratch/lib/pstore-records.sh"
              ${pkgs.bash}/bin/bash "$scratch/test-crash-triage.sh"
              touch $out
            '';

        # shadow-split deploy gate fixtures (pre-deploy §18): the wave-6
        # signature + degradation ladders + the 2026-10-28 STRICT projects
        # legs (empty-subvol FAIL, missing-subvol FAIL for the nofail
        # mount, prepared PASS, parity WARN) + the 2026-11-14 mount-state
        # prelude (live-mounted PASS with the content ladder skipped,
        # foreign-mount FAIL/WARN, automount resolved/unresolved via the
        # phase-2 "after:" table rows). Fixtures drive the gate via
        # SS_ENTRIES_JSON + SS_MOUNTS_FILE — no nix eval runs inside the
        # check; util-linux keeps the findmnt branch available should a
        # fixture ever drop the mount-table hook.
        shadow-split-gate-selftest =
          pkgs.runCommand "shadow-split-gate-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                findutils
                jq
                util-linux
              ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/scripts"
              cp ${root}/scripts/shadow-split-gate.sh "$scratch/scripts/shadow-split-gate.sh"
              cp ${root}/scripts/test-predeploy-shadow-split.sh "$scratch/scripts/test-predeploy-shadow-split.sh"
              ${pkgs.bash}/bin/bash "$scratch/scripts/test-predeploy-shadow-split.sh"
              touch $out
            '';

        # monitor365 event retention: the 03:00 unattended window must
        # never be the retention script's first execution — eval is
        # structurally blind to logic/interpolation bugs inside shell
        # scripts (the 2026-10-23 vacuumHeadroomBytes bare-var class,
        # caught only by reread). Executes the SAME repo file the
        # monitor365BackupScript calls, against real toy DuckDBs.
        monitor365-retention-selftest =
          pkgs.runCommand "monitor365-retention-selftest"
            {
              # NOTE: stdenv's setup re-sets PATH in the builder, so the
              # tool list must be exported INSIDE the script body — an
              # env.PATH attr is silently clobbered (proven by the check's
              # own first failing run: "duckdb: command not found").
              inherit (pkgs) duckdb;
            }
            ''
              export PATH="${pkgs.duckdb}/bin:${pkgs.coreutils}/bin:${pkgs.gnugrep}/bin:${pkgs.bash}/bin"
              scratch=$(mktemp -d)
              cp ${root}/scripts/monitor365-retention.sh "$scratch/monitor365-retention.sh"
              cp ${root}/scripts/test-monitor365-retention.sh "$scratch/test-monitor365-retention.sh"
              bash "$scratch/test-monitor365-retention.sh"
              touch $out
            '';

        # monitor365-helper-tier (2027-01-02): the nightly job that packs the
        # graphical helper's loose screenshot originals into one zstd archive
        # per day and removes them only after `zstd -t` and an exact
        # tar-listing comparison pass. Executes the SAME repo files the
        # monitor365HelperTierScript derivation wraps (services/monitor365.nix),
        # against scratch dirs: dry-run purity, pack + verified delete, part-N
        # stragglers, a failed verification keeping the loose files, refusals,
        # the flock, stale-tmp cleanup.
        monitor365-helper-tier-selftest =
          pkgs.runCommand "monitor365-helper-tier-selftest"
            { }
            ''
              export PATH="${pkgs.zstd}/bin:${pkgs.gnutar}/bin:${pkgs.coreutils}/bin:${pkgs.findutils}/bin:${pkgs.gnugrep}/bin:${pkgs.diffutils}/bin:${pkgs.util-linux}/bin:${pkgs.bash}/bin"
              # The test's default scratch root lives under $HOME, which is not
              # writable in the sandbox: hand it one.
              export TIER_TEST_ROOT=$(mktemp -d)
              cp ${root}/scripts/monitor365-helper-tier.sh "$TIER_TEST_ROOT/monitor365-helper-tier.sh"
              cp ${root}/scripts/test-monitor365-helper-tier.sh "$TIER_TEST_ROOT/test-monitor365-helper-tier.sh"
              bash "$TIER_TEST_ROOT/test-monitor365-helper-tier.sh"
              touch $out
            '';

        # monitor365 SSO identity heal (ExecStartPre): the classifier that
        # decides whether create-admin succeeded, found the identity, or
        # failed. It has taken the control plane down twice by not
        # recognising an upstream wording (2026-10-28 22:54 → restart loop
        # → start-limit-hit), and its failure mode is inverted from the
        # usual one: a miscategorised result kills the service it heals.
        # The fixture stubs `monitor365-server`, so no DuckDB is needed.
        # Two legs: the repo text, then the RENDERED wrapper the unit
        # actually execs — the rendered leg is also what proves the
        # ExecStartPre still passes an admin email as argv[1].
        monitor365-sso-identity-selftest =
          let
            preStartEntries =
              inputs.self.nixosConfigurations.evo-x2.config.systemd.services.monitor365-server.serviceConfig.ExecStartPre;
            entry = lib.findFirst (e: lib.hasInfix "monitor365-ensure-sso-identity" e) null preStartEntries;
            callSite = lib.splitString " " entry;
            rendered = builtins.head callSite;
            callSiteEmail = builtins.elemAt callSite 1;
          in
          pkgs.runCommand "monitor365-sso-identity-selftest" { } ''
            export PATH="${pkgs.coreutils}/bin:${pkgs.gnugrep}/bin:${pkgs.bash}/bin"
            scratch=$(mktemp -d)
            cp ${root}/scripts/monitor365-ensure-sso-identity.sh "$scratch/monitor365-ensure-sso-identity.sh"
            cp ${root}/scripts/test-monitor365-ensure-sso-identity.sh "$scratch/test-monitor365-ensure-sso-identity.sh"

            # Call-site contract: the unit must hand the heal an email.
            case '${callSiteEmail}' in
              ?*@?*) : ;;
              *)
                echo "FAIL: ExecStartPre passes no admin email (argv[1]='${callSiteEmail}')"
                exit 1
                ;;
            esac

            echo "== repo text =="
            bash "$scratch/test-monitor365-ensure-sso-identity.sh"

            echo "== rendered wrapper =="
            MONITOR365_SSO_IDENTITY_SCRIPT=${rendered} \
              bash "$scratch/test-monitor365-ensure-sso-identity.sh"
            touch $out
          '';

        # monitor365 additive schema heal (ExecStartPre): the migration
        # upstream never wrote. Its fixture builds a LEGACY DuckDB (users
        # table without the version column), proves the production
        # projection does not bind, then proves the heal repairs it — plus
        # idempotency and fail-open. The fixture runs against the repo text
        # AND the rendered wrapper the unit execs, and asserts the
        # ExecStartPre passes the database path as argv[1].
        monitor365-heal-schema-selftest =
          let
            preStartEntries =
              inputs.self.nixosConfigurations.evo-x2.config.systemd.services.monitor365-server.serviceConfig.ExecStartPre;
            entry = lib.findFirst (e: lib.hasInfix "monitor365-heal-schema" e) null preStartEntries;
            callSite = lib.splitString " " entry;
            rendered = builtins.head callSite;
            callSiteDb = builtins.elemAt callSite 1;
          in
          pkgs.runCommand "monitor365-heal-schema-selftest" { } ''
            export PATH="${pkgs.coreutils}/bin:${pkgs.gnugrep}/bin:${pkgs.bash}/bin:${pkgs.duckdb}/bin"
            scratch=$(mktemp -d)
            cp ${root}/scripts/monitor365-heal-schema.sh "$scratch/monitor365-heal-schema.sh"
            cp ${root}/scripts/test-monitor365-heal-schema.sh "$scratch/test-monitor365-heal-schema.sh"

            # Call-site contract: the heal needs the DB file it heals.
            case '${callSiteDb}' in
              *.duckdb) : ;;
              *)
                echo "FAIL: ExecStartPre passes no DuckDB path (argv[1]='${callSiteDb}')"
                exit 1
                ;;
            esac

            echo "== repo text =="
            bash "$scratch/test-monitor365-heal-schema.sh"

            echo "== rendered wrapper =="
            MONITOR365_HEAL_SCHEMA_SCRIPT=${rendered} \
              bash "$scratch/test-monitor365-heal-schema.sh"
            touch $out
          '';

        # monitor365 pool-copy concurrency guard (ExecStartPre): the REAL
        # ordering after the wants-edge drop — After= alone orders nothing
        # across independent timer transactions (2026-11-21 review
        # finding: the dropped edge had silently emptied `after` of any
        # force). The fixture stubs systemctl and walks the is-active
        # state matrix: busy states refuse, dead states proceed, an
        # unreadable state fails closed. Eval legs pin the un-couple: the
        # unit must exec the guard, must keep the after= intent edge, and
        # must NOT re-gain any hard dependency on the backup unit (the
        # nightly double-fire regression this whole fix exists for).
        monitor365-pool-copy-guard-selftest =
          let
            poolSvc = inputs.self.nixosConfigurations.evo-x2.config.systemd.services.monitor365-pool-copy;
            preEntry = poolSvc.serviceConfig.ExecStartPre;
            optList = v: if lib.isList v then v else [ ];
            hardDeps =
              (optList (poolSvc.wants or [ ]))
              ++ (optList (poolSvc.requires or [ ]))
              ++ (optList (poolSvc.bindsTo or [ ]));
          in
          assert lib.hasInfix "monitor365-pool-copy-guard" preEntry;
          assert !(lib.elem "monitor365-server-backup.service" hardDeps);
          assert lib.elem "monitor365-server-backup.service" (optList (poolSvc.after or [ ]));
          pkgs.runCommand "monitor365-pool-copy-guard-selftest" { } ''
            export PATH="${pkgs.coreutils}/bin:${pkgs.gnugrep}/bin:${pkgs.bash}/bin"
            scratch=$(mktemp -d)
            cp ${root}/scripts/monitor365-pool-copy-guard.sh "$scratch/monitor365-pool-copy-guard.sh"
            cp ${root}/scripts/test-monitor365-pool-copy-guard.sh "$scratch/test-monitor365-pool-copy-guard.sh"

            echo "== repo text =="
            bash "$scratch/test-monitor365-pool-copy-guard.sh"

            echo "== rendered wrapper =="
            MONITOR365_POOL_COPY_GUARD_SCRIPT=${preEntry} \
              bash "$scratch/test-monitor365-pool-copy-guard.sh"
            touch $out
          '';

        # Rendered-artifact leg of the retention fixture: the repo-file
        # selftest above proves the repo text, but the 03:00 window runs
        # the RENDERED writeShellApplication output, called by the
        # rendered backup script with Nix-interpolated constants — the
        # exact surface eval cannot see (the 2026-10-23 vacuumHeadroomBytes
        # bare-var class). This check builds the REAL backup script via
        # the evo-x2 config, asserts the rendered call-site contract, and
        # executes the rendered retention script the call site references
        # through the same toy-DB legs.
        monitor365-retention-rendered =
          let
            backupExecStart =
              inputs.self.nixosConfigurations.evo-x2.config.systemd.services.monitor365-server-backup.serviceConfig.ExecStart;
          in
          pkgs.runCommand "monitor365-retention-rendered" { } ''
            export PATH="${pkgs.duckdb}/bin:${pkgs.coreutils}/bin:${pkgs.gnugrep}/bin:${pkgs.bash}/bin"
            backup="${backupExecStart}"

            # Call-site contract: every retention constant must render
            # as a quoted numeric — a bare var, an empty string, or a
            # wrong key renders differently and fails here.
            for kv in RETENTION_DAYS VACUUM_INTERVAL_S VACUUM_HEADROOM_B; do
              grep -qE "$kv=\"[0-9]+\"" "$backup" \
                || { echo "FAIL: $kv not a quoted numeric in the rendered backup script"; exit 1; }
            done

            # No uninterpolated Nix may survive rendering: the backup
            # script legitimately contains zero literal dollar-brace
            # sequences (shell params use "$var" style; a future shell
            # expansion must be escaped in the module and re-checked).
            if grep -q '[$]{' "$backup"; then
              grep -n '[$]{' "$backup" | head -3
              echo "FAIL: uninterpolated Nix expression left in the rendered backup script"
              exit 1
            fi

            # The call site must reference the rendered retention
            # script, and that wrapper must carry its own runtimeInputs —
            # a dropped duckdb from the writeShellApplication would die
            # at 03:00 even though the harness PATH here masks it.
            retention=$(grep -oE '/nix/store/[a-z0-9]+-monitor365-retention/bin/monitor365-retention' "$backup" | head -n1)
            [ -x "$retention" ] || { echo "FAIL: no executable rendered retention script in the call site"; exit 1; }
            grep -qE '/nix/store/[a-z0-9]+-duckdb[^/ ]*/bin' "$retention" \
              || { echo "FAIL: rendered retention wrapper lacks its own duckdb runtimeInput"; exit 1; }

            # Execute the RENDERED script through the same toy-DB legs.
            MONITOR365_RETENTION_SCRIPT="$retention" bash ${root}/scripts/test-monitor365-retention.sh
            touch $out
          '';

        # Forgejo runner cache size cap (2026-11-29): the eviction planner
        # decides what tens of GiB of CI cache lose, so a wrong class, order
        # or age gate would delete warm cache or leave the cap unenforced.
        # Leg 1 runs the repo text, leg 2 the RENDERED wrapper the timer
        # execs, after asserting the call-site contract.
        ci-runner-cache-trim-selftest = pkgs.runCommand "ci-runner-cache-trim-selftest" { } ''
          export PATH="${pkgs.coreutils}/bin:${pkgs.findutils}/bin:${pkgs.gawk}/bin:${pkgs.util-linux}/bin:${pkgs.gnugrep}/bin:${pkgs.gnused}/bin:${pkgs.bash}/bin"
          scratch=$(mktemp -d)
          cp ${root}/scripts/ci-runner-cache-trim.sh "$scratch/ci-runner-cache-trim.sh"
          cp ${root}/scripts/test-ci-runner-cache-trim.sh "$scratch/test-ci-runner-cache-trim.sh"
          bash "$scratch/test-ci-runner-cache-trim.sh"
          touch $out
        '';

        ci-runner-cache-trim-rendered =
          let
            services = inputs.self.nixosConfigurations.evo-x2.config.systemd.services;
            trimUnit = lib.findFirst (
              name: lib.hasInfix "forgejo-runner-" name && lib.hasSuffix "-cache-trim" name
            ) null (lib.attrNames services);
            trim = services.${trimUnit};
            # Call-site contract: the cap, floor and age gate must reach the
            # script as numeric strings (a bare var or an empty string
            # renders differently and fails here). ExecStart is the unit
            # script NixOS derives from `script`; the wrapper path is read
            # out of that script below.
            contract =
              assert lib.isString trimUnit && trimUnit != null;
              assert trim.environment.CI_CACHE_LIMIT_BYTES == "53687091200";
              assert trim.environment.CI_CACHE_TARGET_BYTES == "42949672960";
              assert trim.environment.CI_CACHE_MIN_AGE_SECONDS == "86400";
              # NixOS renders ExecStart with one trailing space; substring keeps
              # the store context (a bare string would not put the script in the sandbox).
              builtins.substring 0 (
                builtins.stringLength trim.serviceConfig.ExecStart - 1
              ) trim.serviceConfig.ExecStart;
          in
          pkgs.runCommand "ci-runner-cache-trim-rendered" { } ''
            export PATH="${pkgs.coreutils}/bin:${pkgs.findutils}/bin:${pkgs.gawk}/bin:${pkgs.util-linux}/bin:${pkgs.gnugrep}/bin:${pkgs.gnused}/bin:${pkgs.bash}/bin"
            unit_script="${contract}"
            trim=$(sed -n 's|^exec \(.*-forgejo-runner-cache-trim/bin/forgejo-runner-cache-trim\)$|\1|p' "$unit_script")
            [ -n "$trim" ] && [ -x "$trim" ] \
              || { echo "FAIL: the trim unit does not exec its writeShellApplication wrapper: '$trim' (unit script $unit_script)"; exit 1; }
            # The wrapper must carry every tool the script calls: a dropped
            # input from the writeShellApplication dies on the timer even
            # though the harness PATH here masks it (the first build of this
            # check found grep and sed missing exactly that way).
            for tool in coreutils findutils gawk gnugrep gnused util-linux; do
              grep -q "/[^/ ]*-''${tool}[^/ ]*/bin" "$trim" \
                || { echo "FAIL: rendered trim wrapper lacks its own $tool runtimeInput"; exit 1; }
            done
            # With no PATH of its own, the wrapper still runs on its inputs
            # and stops at the script's first guard with the script's own
            # message, not at "command not found".
            bare=$(env -i PATH=/nonexistent "$trim" 2>&1) || bare_rc=$?
            echo "$bare" | grep -q "ERROR: root is not a directory: /mnt/buildcache/ci-runner-cache" \
              || { echo "FAIL: wrapper without an inherited PATH does not reach the script: rc=$bare_rc $bare"; exit 1; }
            CI_CACHE_TRIM_SCRIPT="$trim" bash ${root}/scripts/test-ci-runner-cache-trim.sh
            touch $out
          '';

        # signoz-retention (2026-11-28): the metrics/traces/logs TTL converger
        # against stubbed curl + clickhouse-client. Leg 1: the repo text.
        signoz-retention-selftest = pkgs.runCommand "signoz-retention-selftest" { } ''
          export PATH="${pkgs.jq}/bin:${pkgs.gawk}/bin:${pkgs.gnused}/bin:${pkgs.coreutils}/bin:${pkgs.gnugrep}/bin:${pkgs.bash}/bin"
          scratch=$(mktemp -d)
          cp ${root}/scripts/signoz-retention.sh "$scratch/signoz-retention.sh"
          cp ${root}/scripts/test-signoz-retention.sh "$scratch/test-signoz-retention.sh"
          bash "$scratch/test-signoz-retention.sh"
          touch $out
        '';

        # Leg 2: the RENDERED wrapper the unit execs. The unit's environment
        # is checked here at eval time (every key the script requires, each
        # equal to the declared value); the wrapper must carry its own
        # curl/jq/clickhouse runtimeInputs and pass the same legs (the
        # harness' stubs shadow the PATH the wrapper prepends).
        signoz-retention-rendered =
          let
            host = inputs.self.nixosConfigurations.evo-x2.config;
            unit = host.systemd.services.signoz-retention;
            retention = host.services.signoz.retentionDays;
            clickhouse = host.services.signoz.settings.clickhouse;
            expectedEnvironment = {
              SIGNOZ_URL = "http://${host.services.signoz.settings.queryService.host}:${toString host.services.signoz.settings.queryService.port}";
              DB_METRICS = clickhouse.database;
              DB_TRACES = clickhouse.tracesDatabase;
              DB_LOGS = clickhouse.logsDatabase;
              RETENTION_DAYS_METRICS = toString retention.metrics;
              RETENTION_DAYS_TRACES = toString retention.traces;
              RETENTION_DAYS_LOGS = toString retention.logs;
            };
            splitEntry =
              entry:
              lib.nameValuePair (builtins.head (lib.splitString "=" entry)) (
                lib.concatStringsSep "=" (builtins.tail (lib.splitString "=" entry))
              );
            renderedEnvironment = builtins.listToAttrs (map splitEntry unit.serviceConfig.Environment);
            missingOrWrong = lib.filterAttrs (
              name: value: renderedEnvironment.${name} or null != value
            ) expectedEnvironment;
            wrapper =
              if missingOrWrong == { } then
                unit.script
              else
                throw "signoz-retention.service environment does not match services.signoz: ${builtins.toJSON missingOrWrong}";
          in
          pkgs.runCommand "signoz-retention-rendered" { } ''
            export PATH="${pkgs.jq}/bin:${pkgs.gawk}/bin:${pkgs.gnused}/bin:${pkgs.coreutils}/bin:${pkgs.gnugrep}/bin:${pkgs.bash}/bin"
            wrapper=${lib.escapeShellArg wrapper}
            [ -x "$wrapper" ] || { echo "FAIL: unit ExecStart is not an executable wrapper: $wrapper"; exit 1; }
            for tool in curl jq clickhouse; do
              grep -qE "/nix/store/[a-z0-9]+-[a-z0-9.-]*$tool[a-z0-9.-]*/bin" "$wrapper" \
                || { echo "FAIL: rendered wrapper lacks its $tool runtimeInput"; exit 1; }
            done
            SIGNOZ_RETENTION_SCRIPT="$wrapper" bash ${root}/scripts/test-signoz-retention.sh
            touch $out
          '';
        # comparison contract — match, mismatch, and the two unknown
        # branches (empty running rev, empty locked rev) plus nixos-version
        # JSON field extraction. The LIVE probe needs /run/current-system, so
        # this fixture run is the whole testable contract; the script also
        # carries the advisory-vs-blocking exit semantics pre-deploy §0 uses.
        flake-lock-audit-selftest = pkgs.runCommand "flake-lock-audit-selftest" { } ''
          scratch=$(mktemp -d)
          mkdir -p "$scratch/scripts"
          cp ${root}/scripts/flake-lock-audit.sh "$scratch/scripts/flake-lock-audit.sh"
          export PATH=${pkgs.jq}/bin:${pkgs.git}/bin:${pkgs.bash}/bin:$PATH
          ${pkgs.bash}/bin/bash "$scratch/scripts/flake-lock-audit.sh" --selftest
          touch $out
        '';

        # A float can record a narHash that no fetch of the recorded rev yields
        # (four times, last on 2026-12-22: nix-email). This run is the whole
        # contract of the tool that detects it: a real nix, no network, two
        # throwaway git repositories, a sound lock and a poisoned one.
        verify-lock-float-selftest = pkgs.runCommand "verify-lock-float-selftest" { } ''
          scratch=$(mktemp -d)
          mkdir -p "$scratch/scripts"
          cp ${root}/scripts/verify-lock-float.sh "$scratch/scripts/verify-lock-float.sh"
          cp ${root}/scripts/test-verify-lock-float.sh "$scratch/scripts/test-verify-lock-float.sh"
          export PATH=${pkgs.coreutils}/bin:${pkgs.nix}/bin:${pkgs.git}/bin:${pkgs.bash}/bin:$PATH
          ${pkgs.bash}/bin/bash "$scratch/scripts/test-verify-lock-float.sh"
          touch $out
        '';

        # Rendered-uniqueness contract for system-health's per-service emit
        # loop (fleet-stabilization F28/F29; the 2026-10-18..25 dup-row
        # blindness class): the REAL rendered collector script (evo-x2 unit
        # ExecStart) must carry a duplicate-free, complete quoted service
        # list in its `for svc in …` loop. A registry fan-out regression
        # re-duplicating rows (whole-scrape rejection, host metrics blind)
        # then fails HERE at check time, not after 7 blind days.
        system-health-rendered-unique =
          let
            host = inputs.self.nixosConfigurations.evo-x2;
            execStart = host.config.systemd.services.system-health-metrics.serviceConfig.ExecStart;
            cfg = host.config.services.system-health;
            allMonitored = lib.unique (cfg.monitoredServices ++ cfg.extraMonitoredServices);
          in
          pkgs.runCommand "system-health-rendered-unique"
            {
              expectedCount = toString (builtins.length allMonitored);
              expectedList = lib.concatStringsSep " " allMonitored;
            }
            ''
              set -u
              fail() { echo "SELFTEST FAIL: $1"; exit 1; }
              script="${execStart}"
              line="$(grep -F "for svc in" "$script" | head -1)"
              [ -n "$line" ] || fail "rendered collector lost its 'for svc in' loop"
              list="$(printf '%s' "$line" | sed -e "s/.*for svc in //" -e "s/;.*//")"
              [ -n "$list" ] || fail "per-service list rendered empty"
              dups="$(printf '%s' "$list" | grep -oE "'[^']+'" | sort | uniq -d | tr '\n' ' ')"
              [ -z "$dups" ] || fail "rendered per-service list carries duplicates (the 2026-10-18 dup-row class): $dups"
              n="$(printf '%s' "$list" | grep -oE "'[^']+'" | wc -l)"
              [ "$n" = "$expectedCount" ] || fail "rendered list has $n entries, expected $expectedCount — dedupe dropped or added entries"
              for s in $expectedList; do
                printf '%s' "$list" | grep -qF "'$s'" || fail "service $s missing from rendered list"
              done
              echo "system-health-rendered-unique: $n services, zero duplicates (dup-row class pinned)"
              touch $out
            '';

        # fod-hash-diff selftest (2026-10-23): pins the batch stale-FOD
        # patcher's parser (specified/got pairs from a keep-going log) and its
        # site classification — a literal in real code is live, the same
        # literal in a full-line comment is history and must NOT be rewritten.
        # Both legs run against throwaway fixture trees via FHD_ROOT, so they
        # do not drift with this repo's shim inventory.
        fod-hash-diff-selftest = pkgs.runCommand "fod-hash-diff-selftest" { } ''
          scratch=$(mktemp -d)
          mkdir -p "$scratch/scripts"
          cp ${root}/scripts/fod-hash-diff.sh "$scratch/scripts/fod-hash-diff.sh"
          export PATH=${pkgs.gnugrep}/bin:${pkgs.gnused}/bin:${pkgs.gawk}/bin:${pkgs.coreutils}/bin:${pkgs.bash}/bin:$PATH
          ${pkgs.bash}/bin/bash "$scratch/scripts/fod-hash-diff.sh" --selftest
          touch $out
        '';

        # The 2026-10-17 deploy-pipeline optimizations (deploy_restart
        # timeout bounds, content-addressed check-#1 stamp, the
        # race-detector manifest fold, the parallel probe batch) shipped
        # with zero persisted tests — one silent regression reintroduces
        # the 27-min provisioner hang or the use-before-set probe batch.
        # Same staging doctrine as pre-deploy-metrics-selftest: the test
        # extracts the LIVE function texts from the deployed scripts, so
        # it always exercises what ships.
        deploy-pipeline-selftest = pkgs.runCommand "deploy-pipeline-selftest" { } ''
          scratch=$(mktemp -d)
          mkdir -p "$scratch/scripts"
          cp ${root}/scripts/test-deploy-pipeline.sh "$scratch/scripts/test-deploy-pipeline.sh"
          cp ${root}/scripts/deploy.sh "$scratch/scripts/deploy.sh"
          cp ${root}/scripts/pre-deploy-check.sh "$scratch/scripts/pre-deploy-check.sh"
          # git is a buildInput, not an assumption: the stamp-key fixture
          # group builds a throwaway repo and hashes its tracked state.
          export PATH=${pkgs.git}/bin:$PATH
          ${pkgs.bash}/bin/bash "$scratch/scripts/test-deploy-pipeline.sh"
          touch $out
        '';

        # maintenance-entry-gate selftest: runs the BUILT gate binary's
        # 10-scenario fixture selftest (PSI band boundaries, trip-recency
        # window, fail-open PSI-less kernel, clock-skew) — the freeze
        # #19/#20/#21 admission gate every migrate-* script and
        # btrfs-gc-guard delegate to. Testing the store artifact proves
        # the build (writeShellApplication + shellcheck) AND the verdict
        # logic in one shot.
        maintenance-entry-gate-selftest = pkgs.runCommand "maintenance-entry-gate-selftest" { } ''
          ${pkgs.maintenance-entry-gate}/bin/maintenance-entry-gate selftest
          touch $out
        '';

        # psi-wait-gate selftest: the waiting twin's 13-scenario fixture run
        # (first-check admit, band boundary, budget-exhaustion-proceeds,
        # storm→calm re-check, trip-window hold, fail-open PSI-less,
        # on-exhausted refuse + refuse-admits-when-calm — freeze #56; plus the
        # multi-line last-trip legs 2026-12-07: all-aged admits, newest-fresh
        # holds) — the M16 socket-activation ordering primitive. Same store-artifact
        # proof shape as the gate above.
        psi-wait-gate-selftest = pkgs.runCommand "psi-wait-gate-selftest" { } ''
          ${pkgs.psi-wait-gate}/bin/psi-wait-gate selftest
          touch $out
        '';

        # post-crash-calm-gate selftest: the boot barrier's 13-assertion /
        # 8-scenario fixture run (boot calm-first-probe admit + stamp, boot
        # refuse-at-zero-cap + stamp cleared, boot poll-then-admit, boot
        # refuse-at-wait-cap, non-boot single-probe refusal with exit 0 and a
        # distinct line + stamp cleared, non-boot calm admit, unknown state is
        # non-boot, default entry gate present) — wired 2026-11-05 with the
        # module that consumes it; the non-boot legs added 2026-12-31 so a
        # switch during a storm cannot hold the activation for the 60-min wait.
        # Linux-only (the wayland-wait-gate-selftest trap above): the gate's
        # closure carries systemd, which nixpkgs refuses to evaluate on darwin,
        # and from 2026-12-31 the aarch64-darwin leg of `nix flake check
        # --all-systems` refused on it — so did the pre-commit walk of every
        # commit with an eval-relevant diff (read on a pristine master tip,
        # 2027-01-01). A named no-op keeps the check name set stable.
        post-crash-calm-gate-selftest =
          if pkgs.stdenv.hostPlatform.isLinux then
            pkgs.runCommand "post-crash-calm-gate-selftest" { } ''
              ${pkgs.post-crash-calm-gate}/bin/post-crash-calm-gate selftest
              touch $out
            ''
          else
            pkgs.runCommand "post-crash-calm-gate-selftest-linux-only-noop" { } ''
              touch $out
            '';

        # post-crash-calm-gate wiring pin (2026-12-31): a switch during a storm
        # must not hold its activation for the gate's 60-min wait (2026-11-25,
        # 2026-12-31). The gate is an inactive oneshot (no RemainAfterExit) that
        # carries the admit stamp and passes --admit-stamp; the gated llama
        # units Requires+After it and carry ConditionPathExists on that stamp,
        # so a non-boot refusal exits 0 and skips them (the selftest's non-boot
        # legs prove the script; this pins the rendered evo-x2 units).
        post-crash-calm-gate-wiring =
          let
            evo = inputs.self.nixosConfigurations.evo-x2.config;
            gate = evo.services.post-crash-calm-gate;
            forceEnabled = inputs.self.nixosConfigurations.evo-x2.extendModules {
              modules = [
                { services.llama-rag.reranker.enable = lib.mkOverride 50 true; }
              ];
            };
            gateUnit = evo.systemd.services.post-crash-calm-gate;
            gated = {
              llama-embeddings = evo.systemd.services.llama-embeddings;
              llama-reranker = forceEnabled.config.systemd.services.llama-reranker;
            };
            checkUnit =
              name: u:
              lib.throwIfNot
                (
                  (u.unitConfig.ConditionPathExists or [ ]) == [ gate.admitStamp ]
                  && lib.elem "post-crash-calm-gate.service" (u.requires or [ ])
                  && lib.elem "post-crash-calm-gate.service" (u.after or [ ])
                )
                "post-crash-calm-gate-wiring: ${name} must Requires+After the gate and carry ConditionPathExists = [ ${gate.admitStamp} ] — a non-boot refusal then skips it instead of failing or stalling a switch"
                true;
          in
          builtins.deepSeq
            [
              (lib.throwIfNot (
                gateUnit.serviceConfig.Type or null == "oneshot"
              ) "post-crash-calm-gate-wiring: gate unit is not Type=oneshot" true)
              (lib.throwIfNot ((gateUnit.serviceConfig.RemainAfterExit or false) == false)
                "post-crash-calm-gate-wiring: gate unit sets RemainAfterExit — an active gate is never re-probed by a gated unit's start, and a refused gate left active would keep the fleet down without a fresh probe"
                true
              )
              (lib.throwIfNot (lib.hasInfix "--admit-stamp ${gate.admitStamp}" (
                gateUnit.serviceConfig.ExecStart or ""
              )) "post-crash-calm-gate-wiring: gate ExecStart lost --admit-stamp ${gate.admitStamp}" true)
              (lib.throwIfNot (
                gateUnit.serviceConfig.TimeoutStartSec or null == "65min"
              ) "post-crash-calm-gate-wiring: gate TimeoutStartSec is not maxWaitMin+5 (65min)" true)
              (lib.mapAttrs checkUnit gated)
            ]
            (
              pkgs.runCommand "post-crash-calm-gate-wiring-check" { } ''
                echo "calm-gate wiring OK (inactive oneshot + admit stamp; llama-embeddings, llama-reranker ConditionPathExists)" > $out
              ''
            );

        # wayland-wait-gate selftest: the ten-scenario fixture run of the exec
        # gate keepassxc.service starts through (nothing listens, listening
        # socket, WAYLAND_DISPLAY honored, stale WAYLAND_DISPLAY, compositor up
        # after the wait began, zero budget, sockets outside the runtime
        # directory, usage, argument and exit-status pass-through). Same
        # store-artifact proof shape as the gates above: systemd-socket-activate
        # stands in for the compositor.
        # Linux-only (the same trap as prom-tmp-janitor-selftest below): the
        # gate's closure carries iproute2, which nixpkgs refuses to evaluate on
        # darwin, and the aarch64-darwin leg of `nix flake check --all-systems`
        # broke on it (2026-12-16). A named no-op keeps the check name set
        # stable across systems.
        wayland-wait-gate-selftest =
          if pkgs.stdenv.hostPlatform.isLinux then
            pkgs.runCommand "wayland-wait-gate-selftest" { } ''
              ${pkgs.wayland-wait-gate}/bin/wayland-wait-gate selftest
              touch $out
            ''
          else
            pkgs.runCommand "wayland-wait-gate-selftest-linux-only-noop" { } ''
              touch $out
            '';

        # io-attribution.sh — the measured-window IO attribution loop the
        # 2026-10-31 + 2026-11-02 storm sessions scriptified after two
        # consecutive ad-hoc pipeline manglings. The selftest pins the delta
        # math (20 MiB / 20 s), the /proc/diskstats field map (sectors f6/f10,
        # ms_io f13 — the §d1 ms-as-sector trap), the major:minor io.stat key
        # form (the §d3 name-grep trap), by-id device resolution, and the
        # measured-window annotation — against fixture trees.
        io-attribution-selftest = pkgs.runCommand "io-attribution-selftest" { } ''
          scratch=$(mktemp -d)
          cp ${root}/scripts/io-attribution.sh "$scratch/io-attribution.sh"
          ${pkgs.bash}/bin/bash "$scratch/io-attribution.sh" selftest
          touch $out
        '';

        # thermal-pstate-guard.sh flips the amd_pstate driver mode
        # (active<->guided) on hysteresis over hwmon sensors — the
        # freeze #8-#14 thermal-ceiling family's enforcement leg (a
        # written "no heavy builds" gate was violated within the hour
        # it was written). Runs the REAL committed script against
        # fixture sysfs trees (pre-deploy-metrics-selftest staging
        # shape): enter/exit hysteresis, snapshot restore, external-
        # override adoption, blind-sensor degradation.
        thermal-pstate-guard-selftest =
          pkgs.runCommand "thermal-pstate-guard-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
              ];
            }
            ''
              scratch=$(mktemp -d)
              cp ${root}/scripts/thermal-pstate-guard.sh "$scratch/thermal-pstate-guard.sh"
              ${pkgs.bash}/bin/bash "$scratch/thermal-pstate-guard.sh" selftest
              touch $out
            '';

        # bun-memory-watchdog fixture selftest: kills the 17 GiB bun and
        # the exactly-at-threshold bun, spares the 15 GiB bun and the
        # over-threshold non-bun, accumulates the kill counter across
        # sweeps, and stamps prom freshness. Runs the REAL sweep via
        # `sweep-run` subprocesses against a fixture /proc tree.
        bun-memory-watchdog-selftest =
          pkgs.runCommand "bun-memory-watchdog-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
              ];
            }
            ''
              scratch=$(mktemp -d)
              cp ${root}/scripts/bun-memory-watchdog.sh "$scratch/bun-memory-watchdog.sh"
              ${pkgs.bash}/bin/bash "$scratch/bun-memory-watchdog.sh" selftest
              touch $out
            '';

        # Census durability-ring selftest (10-03 07:18→17:00 census gap):
        # runs the REAL ring append against a fixture textfile dir —
        # bounded rotate-last-N under a 300-tick pressure window, whole-block
        # rotation (no torn samples), epoch monotonicity, corrupt-ring
        # self-heal, SIGKILL-corpse tolerance, empty-sample no-op. Plus two
        # static tripwires on the module the fixture cannot see: the ring
        # append must precede the .prom publish (a run killed between the
        # two still leaves its census sample — the incident property), and
        # the ring must never be a .prom (a multi-sample log would poison
        # the node_exporter exposition).
        census-ring-selftest =
          pkgs.runCommand "census-ring-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                gnugrep
              ];
            }
            ''
              scratch=$(mktemp -d)
              cp ${root}/scripts/system-health-census-ring.sh "$scratch/system-health-census-ring.sh"
              # The selftest re-executes the copy via "$0"; /usr/bin/env does not exist in the sandbox.
              sed -i "1s|.*|#!${pkgs.bash}/bin/bash|" "$scratch/system-health-census-ring.sh"
              ${pkgs.bash}/bin/bash "$scratch/system-health-census-ring.sh" selftest
              mod=${root}/modules/nixos/services/system-health.nix
              ring_line=$(grep -n 'bin/system-health-census-ring' "$mod" | head -n 1 | cut -d: -f1)
              mv_line=$(grep -n 'mv "\$TMP" "\$OUT"' "$mod" | head -n 1 | cut -d: -f1)
              if [ -z "$ring_line" ] || [ -z "$mv_line" ] || [ "$ring_line" -ge "$mv_line" ]; then
                echo "FAIL: census ring append missing or not before the .prom publish (ring@$ring_line mv@$mv_line)"
                exit 1
              fi
              if grep -q 'census-memory-ring\.prom' "$mod"; then
                echo "FAIL: census ring path must never end in .prom (node_exporter would scrape a multi-sample log)"
                exit 1
              fi
              touch $out
            '';

        # catalog-inventory selftest: fixture host docs through the REAL
        # union filter — name-union + alphabetical order, first-non-null
        # field precedence (catalog beats integration, any host order),
        # deployments only from enable=true rows with per-host URLs and
        # the deploying host's port, zero-deploy shapes, service-less host
        # in the hosts list. The 3 live eval legs stay live-only (they are
        # the script's value); the jq assembly is the silently-regressible
        # part. Feeds catalog.home.lan's deployment chips.
        catalog-inventory-selftest =
          pkgs.runCommand "catalog-inventory-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                jq
              ];
            }
            ''
              scratch=$(mktemp -d)
              cp ${root}/scripts/catalog-inventory.sh "$scratch/catalog-inventory.sh"
              # /usr/bin/env does not exist in the sandbox.
              sed -i "1s|.*|#!${pkgs.bash}/bin/bash|" "$scratch/catalog-inventory.sh"
              ${pkgs.bash}/bin/bash "$scratch/catalog-inventory.sh" --self-test
              touch $out
            '';

        # Pre-vacuum evidence-gate selftest: fixture-tests the pure helpers
        # (boot-id/date extraction, hex-boundary evidence grep, open-row date
        # matching against UNCHECKED rows only) plus a static tripwire that
        # pre-deploy-check.sh still wires the gate as a deploy-blocking check
        # (a deleted §15 call would go phantom-green otherwise).
        pre-vacuum-gate-selftest =
          pkgs.runCommand "pre-vacuum-gate-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                gnugrep
              ];
            }
            ''
              scratch=$(mktemp -d)
              cp ${root}/scripts/pre-vacuum-evidence-gate.sh "$scratch/pre-vacuum-evidence-gate.sh"
              # The selftest re-executes the copy via "$0"; /usr/bin/env does not exist in the sandbox.
              sed -i "1s|.*|#!${pkgs.bash}/bin/bash|" "$scratch/pre-vacuum-evidence-gate.sh"
              ${pkgs.bash}/bin/bash "$scratch/pre-vacuum-evidence-gate.sh" selftest
              if ! grep -q 'pre-vacuum-evidence-gate.sh' ${root}/scripts/pre-deploy-check.sh; then
                echo "FAIL: pre-deploy-check no longer wires the pre-vacuum evidence gate"
                exit 1
              fi
              touch $out
            '';

        # Browser-history registration-gate smoke selftest: runs the REAL
        # smoke lib against python3 fixture servers (kernel-assigned ports)
        # — the gate-closed PASS, the 400-open-gate regression branch (§f.15
        # of the 2026-10-15 self-review: the leg shipped without a negative
        # test), the no-CSRF-headers branch, the bare-403-without-body
        # branch (the body match is load-bearing), 429-warn, unexpected
        # status — plus a static tripwire that post-deploy-check.sh still
        # sources the lib and calls the smoke (a deleted wiring would go
        # phantom-green).
        browser-history-registration-smoke-selftest =
          pkgs.runCommand "browser-history-registration-smoke-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                curl
                gnugrep
                gnused
                python3
              ];
            }
            ''
              scratch=$(mktemp -d)
              cp ${root}/scripts/lib/browser-history-registration-smoke.sh "$scratch/lib-smoke.sh"
              cp ${root}/scripts/test-browser-history-registration-smoke.sh "$scratch/test.sh"
              # Repoint the test's lib source at the scratch copy and fix
              # the shebang: /usr/bin/env does not exist in the sandbox.
              sed -i "1s|.*|#!${pkgs.bash}/bin/bash|" "$scratch/test.sh"
              sed -i "s|source \"\$here/lib/browser-history-registration-smoke.sh\"|source \"$scratch/lib-smoke.sh\"|" "$scratch/test.sh"
              ${pkgs.bash}/bin/bash "$scratch/test.sh"
              if ! grep -q 'browser_history_registration_smoke' ${root}/scripts/post-deploy-check.sh; then
                echo "FAIL: post-deploy-check no longer wires the registration-gate smoke"
                exit 1
              fi
              touch $out
            '';

        # io-psi-crosscheck selftest: fixture-tests the pure helpers (io_ticks
        # delta math incl. vanished-device drop, max util, cgroup io.pressure
        # ranking with root exclusion + malformed skip + decimal order), runs
        # the evidence mode end-to-end against a mutating fixture stat file,
        # and a static tripwire that deploy.sh still wires the crosscheck
        # beside the PSI refusal line (a deleted call would go phantom-green).
        io-psi-crosscheck-selftest =
          pkgs.runCommand "io-psi-crosscheck-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                gnugrep
              ];
            }
            ''
              scratch=$(mktemp -d)
              cp ${root}/scripts/io-psi-crosscheck.sh "$scratch/io-psi-crosscheck.sh"
              # The selftest re-executes the copy via "$0"; /usr/bin/env does not exist in the sandbox.
              sed -i "1s|.*|#!${pkgs.bash}/bin/bash|" "$scratch/io-psi-crosscheck.sh"
              ${pkgs.bash}/bin/bash "$scratch/io-psi-crosscheck.sh" selftest ${root}/scripts/deploy.sh
              touch $out
            '';

        # io-psi-forensics selftest: durability + retention for the trap-time
        # capture bundles. Fixture-tests (temp bundle dir, /var/tmp untouched):
        # staging→fsync→atomic-rename ordering (the freeze-13/18 vanish class:
        # a logged "bundle written" must imply fsynced bytes), no staging
        # residue, bundle content present, KEEP-newest retention pruning
        # oldest-first — plus source tripwires pinning the fsync-before-
        # rename-before-log order.
        io-psi-forensics-selftest =
          pkgs.runCommand "io-psi-forensics-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                gnugrep
              ];
            }
            ''
              scratch=$(mktemp -d)
              cp ${root}/scripts/io-psi-forensics.sh "$scratch/io-psi-forensics.sh"
              # The selftest re-executes the copy via "$0"; /usr/bin/env does not exist in the sandbox.
              sed -i "1s|.*|#!${pkgs.bash}/bin/bash|" "$scratch/io-psi-forensics.sh"
              ${pkgs.bash}/bin/bash "$scratch/io-psi-forensics.sh" selftest
              touch $out
            '';

        # Guard trip-counter persist-before-log selftest (freeze-13 finding
        # 11): boot-0's first trip reused the death trip's number because the
        # counter file write was page-cache only when the power cut landed.
        # Static tripwires on the module the VM test cannot run mid-storm:
        # the COUNT_FILE write must precede its fsync, and the fsync must
        # precede the "action taken" journal line (the line implies the
        # counter survived), plus the zone/history fsync leg.
        guard-trip-persist-selftest =
          pkgs.runCommand "guard-trip-persist-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                gnugrep
              ];
            }
            ''
              mod=${root}/modules/nixos/services/memory-emergency-guard.nix
              count_l=$(grep -n 'echo "\$tripped_total" > "\$COUNT_FILE"' "$mod" | head -1 | cut -d: -f1)
              # fsync of the state files ONLY (2026-11-26): `sync -f` is a
              # syncfs of the whole root filesystem, booked to the guard's
              # cgroup (median 29.7 MB written per trip run, max 543 MB).
              sync_l=$(grep -n 'sync "\$LAST_TRIP_FILE" "\$COUNT_FILE"' "$mod" | head -1 | cut -d: -f1)
              # The command, not the comment that quotes it (2026-11-26: a
              # prose mention above the trip block put the anchor at a
              # comment line and this check read "order broken" for a day).
              log_l=$(grep -n 'echo "MEMORY EMERGENCY action taken' "$mod" | head -1 | cut -d: -f1)
              zsync_l=$(grep -n 'sync "\$ZONE_FILE" "\$HISTORY_FILE"' "$mod" | head -1 | cut -d: -f1)
              hist_l=$(grep -n 'echo "\$now \$zone" >> "\$HISTORY_FILE"' "$mod" | head -1 | cut -d: -f1)
              if grep -Eq '^[[:space:]]+sync -f ' "$mod"; then
                echo "FAIL: a whole-filesystem flush (sync -f) is back on the trip path"
                exit 1
              fi
              if [ -z "$count_l" ] || [ -z "$sync_l" ] || [ -z "$log_l" ]; then
                echo "FAIL: trip-persist anchors missing (count@$count_l sync@$sync_l log@$log_l)"
                exit 1
              fi
              if [ "$count_l" -ge "$sync_l" ] || [ "$sync_l" -ge "$log_l" ]; then
                echo "FAIL: persist-before-log order broken (count@$count_l must precede sync@$sync_l must precede log@$log_l)"
                exit 1
              fi
              if [ -z "$zsync_l" ] || [ -z "$hist_l" ] || [ "$hist_l" -ge "$zsync_l" ]; then
                echo "FAIL: zone/history fsync leg missing or misordered (hist@$hist_l zsync@$zsync_l)"
                exit 1
              fi
              touch $out
            '';

        # Guard restore-gate io-drain tripwire (2026-10-25 budget-burn
        # class): the socket-restore elif must gate on the io PSI axis —
        # the memory-only gate restored the flm socket INTO active Zone 6
        # storms (memory gauges recover in minutes, io storms leave them
        # untouched), the 21.6 GB cold load re-tripped, and the daily
        # restore budget burned before noon. Static anchors: the option
        # must be declared AND consumed by an awk gate keyed on the
        # $io_psi_some_avg60 variable (the churn re-arm's axis), so a
        # careless edit of the restore elif cannot silently drop the io
        # condition again.
        guard-restore-io-gate-selftest =
          pkgs.runCommand "guard-restore-io-gate-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                gnugrep
              ];
            }
            ''
              mod=${root}/modules/nixos/services/memory-emergency-guard.nix
              grep -q 'restoreIoSomeAvg60ThresholdPercent = lib.mkOption' "$mod" ||
                { echo "FAIL: restoreIoSomeAvg60ThresholdPercent option declaration missing"; exit 1; }
              gate=$(grep -c 'awk -v p="\$io_psi_some_avg60" .* cfg\.restoreIoSomeAvg60ThresholdPercent' "$mod") || true
              if [ "''${gate:-0}" -lt 1 ]; then
                echo "FAIL: restore elif no longer gates on io PSI (io_psi_some_avg60 < restoreIoSomeAvg60ThresholdPercent) — the 2026-10-25 budget-burn class would return"
                exit 1
              fi
              touch $out
            '';

        # Guard PAUSE_FILE silent-cycle observability (2026-10-31 guard
        # census code read): the ioPause branch previously printed NOTHING
        # when a stale PAUSE_FILE existed and no new tree matched — whole
        # classes of no-action cycles were journal-invisible, so a
        # masked-pause bug would have been silent. Static anchors: the
        # stale-pause skip path must emit a "NO new tree matched … existing
        # pause kept" journal line, and the branch must follow the
        # no-file elif (both legs of the elif chain present).
        guard-pause-skip-observability-selftest =
          pkgs.runCommand "guard-pause-skip-observability-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                gnugrep
              ];
            }
            ''
              mod=${root}/modules/nixos/services/memory-emergency-guard.nix
              grep -q 'existing pause kept' "$mod" ||
                { echo "FAIL: stale-PAUSE_FILE skip path no longer emits a journal line — no-action ioPause cycles are journal-invisible again"; exit 1; }
              nofile_l=$(grep -n 'elif \[ ! -f "\$PAUSE_FILE" \]' "$mod" | head -1 | cut -d: -f1)
              kept_l=$(grep -n 'existing pause kept' "$mod" | head -1 | cut -d: -f1)
              if [ -z "$nofile_l" ] || [ -z "$kept_l" ] || [ "$nofile_l" -ge "$kept_l" ]; then
                echo "FAIL: skip-path journal line misordered vs the no-file elif (nofile@$nofile_l kept@$kept_l)"
                exit 1
              fi
              touch $out
            '';

        # DISARMED SEV1 line fires ONCE per no-match streak: the .fired
        # epoch-file gate must sit before the journal echo, the echo must
        # write the gate, and the matching-pause reset must clear it
        # (negative-tested: any leg removed fails the check).
        guard-disarmed-fire-once-selftest =
          pkgs.runCommand "guard-disarmed-fire-once-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                gnugrep
              ];
            }
            ''
              mod=${root}/modules/nixos/services/memory-emergency-guard.nix
              grep -q 'IO_PAUSE_DISARMED_FILE="''${stateDir}/io-pause-nomatch.fired"' "$mod" ||
                { echo "FAIL: DISARMED fired-gate state file missing"; exit 1; }
              fire_l=$(grep -n 'SEV1 IO-PAUSE DISARMED' "$mod" | head -1 | cut -d: -f1)
              gate_l=$(grep -n '\[ ! -f "\$IO_PAUSE_DISARMED_FILE" \]' "$mod" | head -1 | cut -d: -f1)
              set_l=$(grep -n 'echo "\$now" > "\$IO_PAUSE_DISARMED_FILE"' "$mod" | head -1 | cut -d: -f1)
              rm_l=$(grep -n 'rm -f "\$IO_PAUSE_DISARMED_FILE"' "$mod" | head -1 | cut -d: -f1)
              if [ -z "$gate_l" ] || [ "$gate_l" -ge "$fire_l" ]; then
                echo "FAIL: fired-gate does not precede the SEV1 line (gate@$gate_l fire@$fire_l) — the line would re-emit every no-match trip"
                exit 1
              fi
              if [ -z "$set_l" ] || [ "$set_l" -le "$fire_l" ]; then
                echo "FAIL: SEV1 line does not arm the fired-gate after emitting (set@$set_l fire@$fire_l) — gate would never latch"
                exit 1
              fi
              if [ -z "$rm_l" ]; then
                echo "FAIL: matching-pause reset does not clear the fired-gate — a second streak could never fire again"
                exit 1
              fi
              touch $out
            '';

        guard-churn-listener-selftest =
          pkgs.runCommand "guard-churn-listener-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                gnugrep
              ];
            }
            ''
              mod=${root}/modules/nixos/services/memory-emergency-guard.nix
              grep -q 'CHURN_UNITS=".*cfg\.ioChurnUnits}"' "$mod" ||
                { echo "FAIL: ioChurnUnits is no longer rendered into CHURN_UNITS"; exit 1; }
              grep -q 'IO_PAUSE_PATTERNS=".*cfg\.ioPause\.cgroupPatterns}' "$mod" ||
                { echo "FAIL: ioPause.cgroupPatterns is no longer rendered into IO_PAUSE_PATTERNS"; exit 1; }
              hits=$(grep -n '"inboxclean-web.service"' "$mod" | cut -d: -f1)
              count=$(printf '%s\n' "$hits" | grep -c .) || true
              if [ "''${count:-0}" -ne 1 ]; then
                echo "FAIL: expected exactly one declaration of inboxclean-web.service (ioPause.cgroupPatterns only), found ''${count:-0}"
                exit 1
              fi
              pause_start=$(grep -n 'cgroupPatterns = lib.mkOption' "$mod" | head -1 | cut -d: -f1)
              pause_desc=$(grep -n 'description = "Substring patterns selecting' "$mod" | head -1 | cut -d: -f1)
              if [ -z "$pause_start" ] || [ -z "$pause_desc" ]; then
                echo "FAIL: ioPause.cgroupPatterns option anchors missing (start@$pause_start desc@$pause_desc)"
                exit 1
              fi
              if [ "$hits" -le "$pause_start" ] || [ "$hits" -ge "$pause_desc" ]; then
                echo "FAIL: inboxclean-web.service is declared outside the ioPause.cgroupPatterns default list (line $hits, list $pause_start..$pause_desc): back in ioChurnUnits, every trip action stops the dashboard and its listener, and the InboxClean Gatus checks page (2026-11-26 06:57)"
                exit 1
              fi
              touch $out
            '';

        # Guard reader shape (2026-11-26): the guard reads /proc and cgroupfs
        # with `find -print0` and ONE awk that opens each file by getline.
        # The earlier `find -exec awk {} +` handed awk the paths as
        # ARGUMENTS, and gawk treats an unopenable argument as fatal: one
        # process or cgroup vanishing between the listing and the read
        # aborted the whole batch and dropped every later entry (find still
        # exits 0). Measured on the live box: 919 of 1,686 lines in one of
        # four passes, a fresh process missed in 34 of 40 passes under churn.
        guard-reader-shape-selftest =
          pkgs.runCommand "guard-reader-shape-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                gnugrep
              ];
            }
            ''
              mod=${root}/modules/nixos/services/memory-emergency-guard.nix
              if grep -Eq '^[[:space:]]*timeout .*find .*-exec awk' "$mod"; then
                echo "FAIL: find -exec awk is back: an unopenable file argument aborts the whole awk batch (truncated process map, wrong top mover)"
                exit 1
              fi
              readers=$(grep -c 'getline line < ' "$mod") || true
              if [ "''${readers:-0}" -lt 3 ]; then
                echo "FAIL: expected the three getline readers (cgroup walk, process scan, thread-state pass), found ''${readers:-0}"
                exit 1
              fi
              touch $out
            '';

        # Guard pause selection rules (2026-11-26, from the first live day of
        # the IO-PAUSE rewrite): inside a *.scope, and inside any cgroup that
        # holds several process groups, a group is pausable only with its own
        # I/O-stall evidence (the guard froze the sshd-session monitor of
        # seven logins and twice the nix-daemon listener on the I/O of the
        # tree beside them). The pause cap counts process GROUPS (one trip
        # SIGSTOPped 10 against a cap of 8).
        guard-stall-evidence-selftest =
          pkgs.runCommand "guard-stall-evidence-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                gnugrep
              ];
            }
            ''
              mod=${root}/modules/nixos/services/memory-emergency-guard.nix
              grep -qF 'case "$cand_cg" in *.scope) needs_stall=1 ;; esac' "$mod" ||
                { echo "FAIL: a *.scope no longer needs per-group stall evidence (frozen sshd monitors class)"; exit 1; }
              grep -qF '[ "$cand_group_count" -le 1 ] || needs_stall=1' "$mod" ||
                { echo "FAIL: a cgroup with several process groups no longer needs per-group stall evidence (frozen nix-daemon listener class)"; exit 1; }
              grep -qF 'if [ "$pause_count" -ge "$IO_PAUSE_MAX_GROUPS" ]; then' "$mod" ||
                { echo "FAIL: the pause cap is no longer checked per process group"; exit 1; }
              touch $out
            '';

        # Guard boot identity (2026-11-26): the per-boot trip baseline keys on
        # the kernel's boot id. The earlier identity, "now minus uptime" with
        # both sides truncated to whole seconds, flips between two adjacent
        # values inside one boot (22 of 40 live samples differed from the
        # stored one), so the baseline re-snapshotted on most runs and
        # trips_this_boot read 0 in a boot with about 300 trips: load_bearing
        # and the per-boot leg of the storm latch never fired.
        guard-boot-id-selftest =
          pkgs.runCommand "guard-boot-id-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                gnugrep
              ];
            }
            ''
              mod=${root}/modules/nixos/services/memory-emergency-guard.nix
              # The source carries the Nix escape, so the pattern says two quotes.
              # A regex, not -F: the source line carries the Nix escape
              # before the brace, and this string must not spell it out.
              grep -Eq 'BOOT_ID_SRC="..[$][{]BOOT_ID_SRC:-/proc/sys/kernel/random/boot_id[}]"' "$mod" ||
                { echo "FAIL: boot identity no longer reads the kernel boot id"; exit 1; }
              grep -qF 'if [ -z "$boot_id" ] || [ "$boot_id" != "$stored_boot_id" ]; then' "$mod" ||
                { echo "FAIL: the per-boot baseline no longer re-snapshots on a changed boot id"; exit 1; }
              if grep -Eq 'boot_epoch|UPTIME_SRC' "$mod"; then
                echo "FAIL: the truncated boot epoch is back (unstable inside one boot)"
                exit 1
              fi
              touch $out
            '';

        # Guard script in the evo-x2 SHAPE must build (2026-11-26). The host
        # configures socketUnits and sacrificeUnits EMPTY (observe-only) and
        # ioPause on; the VM node does not. A per-unit helper called with an
        # empty list renders as a zero-argument call, a shellcheck
        # SC2119/SC2120 finding, and writeShellApplication fails the build:
        # the evo-x2 toplevel was unbuildable for hours while the VM-node
        # variant of the same script built clean. This check evaluates ONLY
        # the guard module with the host's option values and realises its
        # script (shellcheck runs at build time), then pins the three baked
        # host-shape lines so a copy of the VM node's config cannot pass.
        memory-emergency-guard-host-shape-build =
          # Linux-only (the same trap as prom-tmp-janitor-selftest above):
          # the guard module builds a systemd unit, and a darwin eval of
          # pkgs.systemd throws and broke the aarch64-darwin leg of
          # `nix flake check --all-systems` (2026-11-26). A named no-op
          # keeps the check name set stable across systems.
          if pkgs.stdenv.hostPlatform.isLinux then
            let
              guardSource = import (root + "/modules/nixos/services/memory-emergency-guard.nix") { };
              guardModule = guardSource.flake.nixosModules.memory-emergency-guard;
              hostShape = lib.modules.evalModules {
                modules = [
                  # NixOS declares `systemd` itself (a freeform submodule tree);
                  # this module evaluation stands outside NixOS, so the guard's
                  # `systemd.services...` config needs the option to exist.
                  {
                    options.systemd = lib.mkOption {
                      type = lib.types.attrsOf lib.types.anything;
                      internal = true;
                      default = { };
                    };
                  }
                  # The guard pins scripts/deploy.sh's last-trip literal through
                  # `config.assertions` (a NixOS option, absent outside NixOS).
                  {
                    options.assertions = lib.mkOption {
                      type = lib.types.listOf lib.types.anything;
                      internal = true;
                      default = [ ];
                    };
                  }
                  guardModule
                  {
                    services.memory-emergency-guard = {
                      enable = true;
                      socketUnits = [ ];
                      sacrificeUnits = [ ];
                      memoryKill.enable = true;
                      memoryKill.reboot.enable = true;
                      ioPause.enable = true;
                    };
                  }
                ];
                specialArgs = { inherit pkgs; };
              };
              guardExe = hostShape.config.systemd.services.memory-emergency-guard.serviceConfig.ExecStart;
            in
            pkgs.runCommand "memory-emergency-guard-host-shape-build" { } ''
              test -x ${guardExe}
              ${
                if lib.all (assertion: assertion.assertion) hostShape.config.assertions then
                  ""
                else
                  throw "memory-emergency-guard host shape has a failing assertion: ${
                    lib.concatMapStringsSep "; " (assertion: assertion.message) (
                      lib.filter (assertion: !assertion.assertion) hostShape.config.assertions
                    )
                  }"
              }
              grep -q -x -F 'SACRIFICE_UNITS=""' ${guardExe} || { echo "FAIL: sacrifice list is not the empty host shape"; exit 1; }
              grep -q -x -F 'SOCKET_UNITS=""' ${guardExe} || { echo "FAIL: socket list is not the empty host shape"; exit 1; }
              grep -q -x -F 'IO_PAUSE_ENABLE="''${IO_PAUSE_ENABLE:-true}"' ${guardExe} || { echo "FAIL: ioPause is not baked on"; exit 1; }
              grep -q -x -F 'MEMORY_KILL_ENABLE="true"' ${guardExe} || { echo "FAIL: memoryKill is not baked on in the host shape"; exit 1; }
              grep -q -x -F 'MEMORY_REBOOT_ENABLE="true"' ${guardExe} || { echo "FAIL: memoryKill reboot escalation is not baked on in the host shape"; exit 1; }
              touch $out
            ''
          else
            pkgs.runCommand "memory-emergency-guard-host-shape-build-linux-only-noop" { } ''
              echo "skipped: builds the systemd guard script, linux-only" > $out
            '';

        # Boot-evidence-pull selftest: runs the pull script's `selftest`
        # mode (fixture journal through the canonical-section renderer:
        # census counts incl. the real-signature panic census (2026-11-26:
        # command-line echoes and [drm] lines are not counted, `Oops:` is),
        # hex-boundary id8 citation for the pre-vacuum gate incl. a
        # negative control, panic truncation, write-refusal, ClickHouse
        # death-window verdicts alive-fresher / alive-behind / dark /
        # failed / skipped behind a positive-control window (stub
        # clickhouse-client pins the query order and bounds), the pstore +
        # kdump section through a stub journalctl (records, none, no next
        # boot, unreadable journal), section ordering + epoch-ns TZ math)
        # plus static tripwires: the stability remedy doc must still point
        # at the script (doc-drift guard), the script must carry the
        # no-overwrite guard (evidence files are append-only) and must read
        # pstore through the shared library.
        boot-evidence-pull-selftest =
          pkgs.runCommand "boot-evidence-pull-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                gnugrep
                gnused
                gawk
              ];
            }
            ''
              scratch=$(mktemp -d)
              cp ${root}/scripts/boot-evidence-pull.sh "$scratch/boot-evidence-pull.sh"
              # The selftest re-executes the copy via "$0"; /usr/bin/env does not exist in the sandbox.
              sed -i "1s|.*|#!${pkgs.bash}/bin/bash|" "$scratch/boot-evidence-pull.sh"
              # The script resolves scripts/lib/pstore-records.sh relative to its own path.
              mkdir -p "$scratch/lib"
              cp ${root}/scripts/lib/pstore-records.sh "$scratch/lib/pstore-records.sh"
              # The real-dump cascade regression leg reads its fixture from the repo tree.
              BEP_FIXTURE_DIR=${root}/tests/fixtures/boot-evidence-pull ${pkgs.bash}/bin/bash "$scratch/boot-evidence-pull.sh" selftest
              test -f ${root}/tests/fixtures/boot-evidence-pull/b0d70d73-oom-cascade.dump
              grep -q 'boot-evidence-pull.sh' ${root}/docs/agents/stability.md
              grep -q 'REFUSING to overwrite existing evidence file' "$scratch/boot-evidence-pull.sh"
              grep -q 'lib/pstore-records.sh' "$scratch/boot-evidence-pull.sh"
              touch $out
            '';

        # pstore-records library selftest (2026-11-26): the library is
        # SOURCED by boot-evidence-pull.sh (and crash-triage.sh), so its own
        # contract needs its own check: records present, a missing part, no
        # records (gaps stays empty, never gaps=0), no next boot, an
        # unreadable journal (fetch=error), the main-kernel dump shape, the
        # older-systemd MESSAGE fallback, JSON escapes.  Journal reads go
        # through the PSTORE_JOURNALCTL seam (a stub here).
        pstore-records-selftest =
          pkgs.runCommand "pstore-records-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                gnugrep
                gnused
              ];
            }
            ''
              ${pkgs.bash}/bin/bash ${root}/scripts/lib/pstore-records.sh selftest
              touch $out
            '';

        # Boot-evidence scratch gc selftest: age+holder gate fixtures
        # (60h-unheld reclaimed, stale ch scrap reclaimed, fresh kept,
        # live /proc-fd holder kept until released, quiet-mode silence,
        # BEP_GC_AGE_H override).
        boot-evidence-scratch-gc-selftest =
          pkgs.runCommand "boot-evidence-scratch-gc-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                gnugrep
                gnused
                findutils
                procps
                util-linux
              ];
            }
            ''
              scratch=$(mktemp -d)
              cp ${root}/scripts/boot-evidence-scratch-gc.sh "$scratch/boot-evidence-scratch-gc.sh"
              # /usr/bin/env does not exist in the sandbox.
              sed -i "1s|.*|#!${pkgs.bash}/bin/bash|" "$scratch/boot-evidence-scratch-gc.sh"
              ${pkgs.bash}/bin/bash "$scratch/boot-evidence-scratch-gc.sh" selftest
              touch $out
            '';

        # backup-catchup-report selftest: fixture coverage of the pure
        # helpers (newest-snapshot selection incl. non-timestamp noise and
        # missing dirs, prom label matching incl. the prefix-collision
        # class, age math).
        backup-catchup-report-selftest =
          pkgs.runCommand "backup-catchup-report-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                gnugrep
                gnused
              ];
            }
            ''
              scratch=$(mktemp -d)
              cp ${root}/scripts/backup-catchup-report.sh "$scratch/backup-catchup-report.sh"
              # /usr/bin/env does not exist in the sandbox.
              sed -i "1s|.*|#!${pkgs.bash}/bin/bash|" "$scratch/backup-catchup-report.sh"
              ${pkgs.bash}/bin/bash "$scratch/backup-catchup-report.sh" --selftest
              touch $out
            '';

        # Pocket ID secret-rotation automation selftest (guard + auto-rotate):
        # runs the REAL scripts against fixtures — the regenerateSecretsFor
        # stale-list guard (missing -> allow, fresh -> trip with actionable
        # message, old -> allow) and the auto-rotation planner/parser
        # selftest mode (cap, oldest-first, threshold boundary, hidden-file
        # skip, consumer-spec forms) — plus static tripwires on the module
        # wiring: the provisioner must invoke the guard, the auto-rotation
        # unit must exist with a timeout bound and healthz gate, the cv
        # idempotency-gate form must be in the consumer map, and the daily
        # timer must exist. Dry-run never rotates; apply mode is capped at
        # maxPerRun — the selftest exercises everything that does not need
        # a live Pocket ID.
        pocket-id-rotation-selftest =
          pkgs.runCommand "pocket-id-rotation-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                gnugrep
              ];
            }
            ''
              scratch=$(mktemp -d)
              guard=${root}/scripts/pocket-id-regenerate-guard.sh
              auto=${root}/scripts/pocket-id-auto-rotate.sh
              mod=${root}/modules/nixos/services/pocket-id.nix

              # guard: missing file -> allow (recreation path)
              if bash "$guard" "$scratch/missing" c 24; then :; else
                echo "FAIL: guard must allow a missing secret file"
                exit 1
              fi

              # guard: fresh file inside window -> trip, actionable message
              echo x >"$scratch/fresh"
              touch -d "1 hour ago" "$scratch/fresh"
              if bash "$guard" "$scratch/fresh" c 24 2>"$scratch/err"; then
                echo "FAIL: guard must trip on a fresh file still listed"
                exit 1
              fi
              grep -q "regenerateSecretsFor GUARD" "$scratch/err" ||
                { echo "FAIL: guard trip message missing"; exit 1; }
              grep -q "regenerateSecretsFor and redeploy" "$scratch/err" ||
                { echo "FAIL: guard fix hint missing"; exit 1; }

              # guard: old file outside window -> allow
              echo x >"$scratch/old"
              touch -d "3 days ago" "$scratch/old"
              if bash "$guard" "$scratch/old" c 24; then :; else
                echo "FAIL: guard must allow a file older than the window"
                exit 1
              fi

              # auto-rotate: planner/parser selftest mode (real artifact)
              bash "$auto" selftest

              # static tripwires on the module wiring
              grep -q 'getExe regenerateGuard} "\$SECRET_FILE"' "$mod" ||
                { echo "FAIL: provisioner does not invoke the stale-list guard"; exit 1; }
              grep -q 'pocket-id-auto-rotation' "$mod" ||
                { echo "FAIL: auto-rotation service/timer missing"; exit 1; }
              grep -q 'TimeoutStartSec = "20min"' "$mod" ||
                { echo "FAIL: auto-rotation unit lacks its TimeoutStartSec bound"; exit 1; }
              grep -q '/healthz' "$mod" &&
                grep -q 'autoRotateScript' "$mod" ||
                { echo "FAIL: auto-rotation script or healthz gate missing"; exit 1; }
              grep -q 'cv-server@cv-oidc-env:' "$mod" ||
                { echo "FAIL: cv idempotency gate missing from consumer map"; exit 1; }
              grep -q 'OnCalendar = "\*-\*-\* 05:00:00"' "$mod" ||
                { echo "FAIL: auto-rotation daily timer missing"; exit 1; }

              touch $out
            '';

        # A Pocket ID client secret file holds the secret alone (no trailing
        # newline). The provisioner and the auto-rotation wrote every file
        # with `printf '%s\n'` until 2026-12-23, and systemd hands a
        # LoadCredential's bytes as they are: oauth2-proxy (os.ReadFile at use
        # time) sent the newline as part of the secret, Pocket ID's bcrypt
        # compare answered invalid_client at the token exchange, and every
        # client outside the LAN landed on the forward-auth error page while
        # the unit was healthy. Three legs: the repo text of the trimmer and
        # of oauth2-proxy's start-time guard (selftest, then one planted
        # defect at a time, each mutant proven to differ from the original);
        # the RENDERED wrappers the units exec (the provisioner calls the
        # trimmer before its first API step and writes without the newline,
        # the rotation script likewise; the guard sits in oauth2-proxy's
        # ExecStartPre without `+`, so it runs in the sandbox on the
        # credential copy the process reads, and refuses a newline
        # credential); and the writers' tripwires.
        pocket-id-secret-file-selftest =
          let
            host = inputs.self.nixosConfigurations.evo-x2;
            preStartEntries = host.config.systemd.services.oauth2-proxy.serviceConfig.ExecStartPre;
            guardEntry = lib.findFirst (
              e: lib.hasInfix "oauth2-proxy-client-secret-guard" e
            ) null preStartEntries;
            renderedGuard = builtins.head (lib.splitString " " guardEntry);
            # The provisioner's restartTriggers name its script: the store path
            # the unit execs, without reading a built output at eval time.
            provisionExe = lib.head host.config.systemd.services.pocket-id-provision.restartTriggers;
            # The trimmer as the module builds it (same name, inputs and text),
            # so the builder can prove the provisioner names exactly this path.
            trimmer = lib.getExe (
              host.pkgs.writeShellApplication {
                name = "pocket-id-secret-trim";
                runtimeInputs = [ host.pkgs.coreutils ];
                text = builtins.readFile (root + "/scripts/pocket-id-secret-trim.sh");
              }
            );
          in
          assert guardEntry != null;
          assert !lib.hasPrefix "+" guardEntry;
          pkgs.runCommand "pocket-id-secret-file-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                gnugrep
                diffutils
              ];
            }
            ''
              scratch=$(mktemp -d)
              trim=${root}/scripts/pocket-id-secret-trim.sh
              guard=${root}/scripts/oauth2-proxy-client-secret-guard.sh
              auto=${root}/scripts/pocket-id-auto-rotate.sh
              mod=${root}/modules/nixos/services/pocket-id.nix

              # The guard sits in oauth2-proxy's ExecStartPre, in the sandbox
              # (no \`+\`), before the OIDC gate.
              printf '%s\n' ${lib.escapeShellArgs preStartEntries} >"$scratch/prestart.txt"
              guard_line=$(grep -n 'oauth2-proxy-client-secret-guard' "$scratch/prestart.txt" | head -n1 | cut -d: -f1)
              gate_line=$(grep -n 'wait-oidc' "$scratch/prestart.txt" | head -n1 | cut -d: -f1)
              [ -n "$guard_line" ] || { echo "FAIL: oauth2-proxy's ExecStartPre does not run the client secret guard"; exit 1; }
              [ -n "$gate_line" ] || { echo "FAIL: oauth2-proxy's ExecStartPre lost its OIDC gate"; exit 1; }
              [ "$guard_line" -lt "$gate_line" ] ||
                { echo "FAIL: the client secret guard runs after the OIDC gate"; exit 1; }

              # ── leg 1: repo text ─────────────────────────────────────────────
              bash "$trim" selftest
              bash "$guard" selftest

              # A planted defect, one at a time; a mutant that changes nothing proves nothing.
              mutant() {
                local src=$1 expr=$2 label=$3
                # A copy of a store file is read-only (mode 444): start each mutant afresh.
                rm -f "$scratch/mutant.sh"
                cat "$src" >"$scratch/mutant.sh"
                sed -i -E "$expr" "$scratch/mutant.sh"
                if cmp -s "$src" "$scratch/mutant.sh"; then
                  echo "FAIL: mutant '$label' changed nothing: its sed matches no text of $src"
                  exit 1
                fi
                if bash "$scratch/mutant.sh" selftest >"$scratch/mutant.out" 2>&1; then
                  echo "FAIL: mutant '$label' passed the selftest: $(tail -n1 "$scratch/mutant.out")"
                  exit 1
                fi
              }
              mutant "$trim" 's/truncate -s -1 --/truncate -s 0 --/' "trimmer empties the file"
              mutant "$trim" '/touch -d "\$stamp"/d' "trimmer does not restore the time"
              mutant "$trim" 's/= "0a" \]/= "ff" ]/g' "trimmer never sees a newline"
              mutant "$trim" 's/\[ "\$size" -le 1 \]/[ "$size" -lt 0 ]/' "trimmer empties a newline-only file"
              mutant "$trim" 's|log "trimmed trailing newline|chmod 600 "$file" \&\& log "trimmed trailing newline|' "trimmer changes the mode"
              mutant "$trim" 's/while \[ "\$\(last_byte "\$file"\)" = "0a" \] \&\& /while [ "$((cut + 1))" -le 1 ] \&\& /' "trimmer cuts one newline only"
              mutant "$trim" 's/truncate -s -1 --/true --/' "trimmer never cuts"
              mutant "$guard" 's/09 \| 0a \| 0b \| 0c \| 0d \| 20/ff/' "guard refuses no byte"
              mutant "$guard" 's/0a \| 0b/0b/' "guard accepts a newline"
              mutant "$guard" 's/\[ ! -s "\$file" \]/[ ! -e "$file" ]/' "guard accepts an empty credential"
              mutant "$guard" 's/\[ ! -f "\$file" \]/[ ! -e "$file" ] \&\& [ 1 -eq 2 ]/' "guard accepts a missing credential"
              mutant "$guard" 's/holds \$\(stat -c %s -- "\$file"\) bytes/holds $(cat "$file") bytes/' "guard prints the secret"

              # ── leg 2: the rendered wrappers the units exec ────────────────
              mkdir -p "$scratch/secrets" "$scratch/creds"
              printf 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA\n' >"$scratch/secrets/one"
              touch -d "2026-07-22 18:00:00" "$scratch/secrets/one"
              before_time=$(stat -c %y "$scratch/secrets/one")
              ${trimmer} "$scratch/secrets" >"$scratch/trim.out" || { echo "FAIL: the rendered trimmer failed"; exit 1; }
              grep -q 'trimmed trailing newline: one (33 bytes, now 32)' "$scratch/trim.out" ||
                { echo "FAIL: the rendered trimmer did not trim: $(cat "$scratch/trim.out")"; exit 1; }
              [ "$(stat -c %s "$scratch/secrets/one")" -eq 32 ] ||
                { echo "FAIL: the rendered trimmer left the wrong size: $(stat -c %s "$scratch/secrets/one")"; exit 1; }
              [ "$(stat -c %y "$scratch/secrets/one")" = "$before_time" ] ||
                { echo "FAIL: the rendered trimmer changed the time: $(stat -c %y "$scratch/secrets/one")"; exit 1; }
              ${trimmer} "$scratch/secrets" >"$scratch/trim2.out" ||
                { echo "FAIL: the rendered trimmer's second run failed"; exit 1; }
              [ ! -s "$scratch/trim2.out" ] || { echo "FAIL: the rendered trimmer trimmed twice"; exit 1; }

              printf 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA\n' >"$scratch/creds/client-secret"
              if CREDENTIALS_DIRECTORY="$scratch/creds" ${renderedGuard} 2>"$scratch/guard.err"; then
                echo "FAIL: the rendered guard accepted a credential that ends in a newline"
                exit 1
              fi
              grep -q '0x0a' "$scratch/guard.err" ||
                { echo "FAIL: the rendered guard's refusal does not name the byte: $(cat "$scratch/guard.err")"; exit 1; }
              grep -q 'invalid_client' "$scratch/guard.err" ||
                { echo "FAIL: the rendered guard's refusal does not name the symptom: $(cat "$scratch/guard.err")"; exit 1; }
              printf 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA' >"$scratch/creds/client-secret"
              CREDENTIALS_DIRECTORY="$scratch/creds" ${renderedGuard} 2>"$scratch/guard2.err" ||
                { echo "FAIL: the rendered guard refused a newline-free credential: $(cat "$scratch/guard2.err")"; exit 1; }

              # The provisioner names that trimmer, before its first API step,
              # and writes the secret alone.
              grep -q -F -- "${trimmer}" ${provisionExe} ||
                { echo "FAIL: the rendered provisioner does not name the trimmer"; exit 1; }
              trim_line=$(grep -n -F -- "${trimmer}" ${provisionExe} | head -n1 | cut -d: -f1)
              first_step=$(grep -n '=== Pocket ID Provisioning ===' ${provisionExe} | head -n1 | cut -d: -f1)
              [ -n "$first_step" ] || { echo "FAIL: the provisioner's first step was not found"; exit 1; }
              [ "$trim_line" -lt "$first_step" ] ||
                { echo "FAIL: the rendered provisioner runs the trimmer after its first step"; exit 1; }
              grep -q -F "pocket-id-secret-trim/bin/pocket-id-secret-trim \"\$CLIENT_SECRETS_DIR\"" ${provisionExe} ||
                { echo "FAIL: the rendered provisioner does not run the trimmer over its secrets directory"; exit 1; }
              grep -q -F "printf '%s' \"\$CLIENT_SECRET\" > \"\$TMP_SECRET\"" ${provisionExe} ||
                { echo "FAIL: the rendered provisioner does not write the secret alone"; exit 1; }
              if grep -q -F "printf '%s\n' \"\$CLIENT_SECRET\"" ${provisionExe}; then
                echo "FAIL: the rendered provisioner writes a trailing newline again"
                exit 1
              fi

              # ── leg 3: the writers' tripwires on the repo text ──────────────
              grep -q -F 'getExe secretTrim} "$CLIENT_SECRETS_DIR"' "$mod" ||
                { echo "FAIL: the provisioner does not run the trimmer over its secrets directory"; exit 1; }
              grep -q -F "printf '%s' \"\$secret\" >\"\$tmp\"" "$auto" ||
                { echo "FAIL: the auto-rotation does not write the secret alone"; exit 1; }
              if grep -q -F "printf '%s\n' \"\$secret\"" "$auto"; then
                echo "FAIL: the auto-rotation writes a trailing newline again"
                exit 1
              fi

              touch $out
            '';

        # The pre-deploy §11 vendorHash-freshness parsers BLOCK deploys
        # on FOD hash mismatch — the greps they replaced matched output
        # nix never produces and warned "unable to determine status" on
        # every run for two months (the 2026-08 stale-vendorHash class
        # broke two deploys unseen). Fixtures are REAL captured nix
        # output; same staging + through-nix rationale as
        # pre-deploy-metrics-selftest above.
        pre-deploy-vendor-selftest = pkgs.runCommand "pre-deploy-vendor-selftest" { } ''
          scratch=$(mktemp -d)
          mkdir -p "$scratch/scripts/lib"
          cp ${root}/scripts/test-pre-deploy-vendor.sh "$scratch/scripts/test-pre-deploy-vendor.sh"
          cp ${root}/scripts/lib/vendor-freshness.sh "$scratch/scripts/lib/vendor-freshness.sh"
          ${pkgs.bash}/bin/bash "$scratch/scripts/test-pre-deploy-vendor.sh"
          touch $out
        '';

        # The deploy's own outcome record LIED twice (2026-12-11 22:58,
        # 2026-12-12 21:23): a log of "deploy exited code=0" for a run whose
        # output stopped mid-§11 with no summary and no switch. A dead
        # `sudo tee` raises SIGPIPE on the next write, bash dies on it and its
        # EXIT trap reports 0. The trap now records a 0 without the
        # end-of-script marker as UNFINISHED and exits 70. Staged as the real
        # scripts/ tree because the fixture EXTRACTS the trap from deploy.sh
        # (a copy would keep passing while the script regressed).
        deploy-exit-record-selftest = pkgs.runCommand "deploy-exit-record-selftest" { } ''
          scratch=$(mktemp -d)
          mkdir -p "$scratch/scripts"
          cp ${root}/scripts/deploy.sh "$scratch/scripts/deploy.sh"
          cp ${root}/scripts/test-deploy-exit-record.sh "$scratch/scripts/test-deploy-exit-record.sh"
          ${pkgs.bash}/bin/bash "$scratch/scripts/test-deploy-exit-record.sh"
          # Negative leg: without the marker the fixture MUST fail, or it is
          # asserting nothing (same planted-defect discipline as the gate legs).
          sed -i 's/^DEPLOY_REACHED_END=1$/\# marker removed by the negative leg/' "$scratch/scripts/deploy.sh"
          if ${pkgs.bash}/bin/bash "$scratch/scripts/test-deploy-exit-record.sh" > "$scratch/mutant.log" 2>&1; then
            echo "FAIL: the fixture passes a deploy.sh whose end marker was removed"
            cat "$scratch/mutant.log"
            exit 1
          fi
          touch $out
        '';

        # The pre-commit hook's shellcheck leg is the stricter bar
        # (warning; CI's shellcheck job is error-level) but only fires
        # on STAGED files — this fixture proves it end-to-end so
        # "did shellcheck run when X first staged" (2026-09-23 borg
        # drill question) never has to be re-asked: positive run
        # against the REAL hook + a negative mutation (the leg's
        # fail-closed branch removed MUST fail the fixture's S5
        # assert). SHELLCHECK_BIN is pinned because `nix shell`
        # cannot run inside a build sandbox; on the host the test
        # defaults to the hook's exact invocation.
        precommit-shellcheck-leg-selftest =
          pkgs.runCommand "precommit-shellcheck-leg-selftest"
            {
              nativeBuildInputs = [
                pkgs.git
                pkgs.shellcheck
              ];
            }
            ''
              scratch=$(mktemp -d)
              cp ${root}/scripts/test-precommit-shellcheck.sh "$scratch/test.sh"
              export SHELLCHECK_BIN=${pkgs.shellcheck}/bin/shellcheck
              # The script copied to scratch cannot discover the repo,
              # so pin the hook for the positive run too.
              cp ${root}/.githooks/pre-commit "$scratch/real-hook"
              PRECOMMIT_HOOK="$scratch/real-hook" bash "$scratch/test.sh"
              sed 's/all_passed=false/all_passed=true/' "$scratch/real-hook" > "$scratch/mutated-hook"
              if PRECOMMIT_HOOK="$scratch/mutated-hook" bash "$scratch/test.sh" > "$scratch/mut.log" 2>&1; then
                echo "FAIL: mutated hook (fail-closed branch removed) passed the fixture"
                cat "$scratch/mut.log"
                exit 1
              fi
              grep -q "S5 leg no longer fail-closed" "$scratch/mut.log" || {
                echo "FAIL: mutation caught but not by the S5 assert"
                cat "$scratch/mut.log"
                exit 1
              }
              touch $out
            '';

        # The pre-commit nix-parse leg (the auto-commit daemon's
        # broken-intermediate class, 4 swept into history before
        # 2026-09-30): proves the staged-.nix parse gate end-to-end —
        # a broken staged file FAILS, a valid nested one parses, a
        # deletion-only staging skips — plus a mutation negative (the
        # parse command neutered must trip the fixture's P1 assert).
        # Bare `nix-instantiate` resolves from PATH (pinned to pkgs.nix
        # via nativeBuildInputs; on the host that IS the hook's real
        # invocation). Parse-only needs no store: HOME is pinned to a
        # scratch dir so libstore init cannot write anywhere real.
        precommit-nix-parse-selftest =
          pkgs.runCommand "precommit-nix-parse-selftest"
            {
              nativeBuildInputs = [
                pkgs.git
                pkgs.nix
              ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/home"
              export HOME="$scratch/home"
              cp ${root}/scripts/test-precommit-nix-parse.sh "$scratch/test.sh"
              cp ${root}/.githooks/pre-commit "$scratch/real-hook"
              PRECOMMIT_HOOK="$scratch/real-hook" bash "$scratch/test.sh"
              sed 's/nix-instantiate --parse/nix-instantiate --parse-neutered/' "$scratch/real-hook" > "$scratch/mutated-hook"
              if PRECOMMIT_HOOK="$scratch/mutated-hook" bash "$scratch/test.sh" > "$scratch/mut.log" 2>&1; then
                echo "FAIL: mutated hook (parse command neutered) passed the fixture"
                cat "$scratch/mut.log"
                exit 1
              fi
              grep -q "P1" "$scratch/mut.log" || {
                echo "FAIL: mutation caught but not by the P1 assert"
                cat "$scratch/mut.log"
                exit 1
              }
              touch $out
            '';

        # Standing regression test for the pre-commit eval-relevance
        # flake-check skip guard (docs-only form 2026-09-28; widened
        # 2026-11-03 to the shared eval-relevant tree definition after a
        # 22GB full-check run was forced by a .githooks+pipeline.md commit
        # that could not change eval outcome). Proves the classification
        # (non-eval-root + docs-typefile + empty diffs skip; eval-root
        # paths, the eval-parsed buildcache .sh, deletions and renames
        # run it) plus two mutation negatives: narrowing the docs
        # carve-out to .md-only, and dropping the --diff-filter=DR
        # structural leg, must each trip a T assert.
        precommit-eval-skip-selftest =
          pkgs.runCommand "precommit-eval-skip-selftest"
            {
              nativeBuildInputs = [ pkgs.git ];
            }
            ''
              scratch=$(mktemp -d)
              # The test resolves scripts/lib/ relative to its own path
              # (REPO_ROOT = dirname/..), so it must sit at scripts/ depth —
              # a flat $scratch/test.sh copy would point REPO_ROOT at the
              # mktemp PARENT and the lib source would fail (the fixture
              # now fails loud on that, not silently mis-classifying).
              mkdir -p "$scratch/scripts/lib"
              cp ${root}/scripts/test-precommit-eval-skip.sh "$scratch/scripts/test-precommit-eval-skip.sh"
              cp ${root}/scripts/lib/eval-relevant-paths.sh "$scratch/scripts/lib/eval-relevant-paths.sh"
              cp ${root}/.githooks/pre-commit "$scratch/real-hook"
              PRECOMMIT_HOOK="$scratch/real-hook" bash "$scratch/scripts/test-precommit-eval-skip.sh"
              sed "s/(md|html|txt)/(md)/" "$scratch/real-hook" > "$scratch/mutated-hook"
              if PRECOMMIT_HOOK="$scratch/mutated-hook" bash "$scratch/scripts/test-precommit-eval-skip.sh" > "$scratch/mut1.log" 2>&1; then
                echo "FAIL: mutated hook (docs carve-out narrowed to .md-only) passed the fixture"
                cat "$scratch/mut1.log"
                exit 1
              fi
              grep -q "T4" "$scratch/mut1.log" || {
                echo "FAIL: carve-out mutation caught but not by the T4 assert"
                cat "$scratch/mut1.log"
                exit 1
              }
              sed "s/ --diff-filter=DR//" "$scratch/real-hook" > "$scratch/mutated-hook2"
              if PRECOMMIT_HOOK="$scratch/mutated-hook2" bash "$scratch/scripts/test-precommit-eval-skip.sh" > "$scratch/mut2.log" 2>&1; then
                echo "FAIL: mutated hook (structural --diff-filter=DR leg dropped) passed the fixture"
                cat "$scratch/mut2.log"
                exit 1
              fi
              grep -q "T3" "$scratch/mut2.log" || {
                echo "FAIL: structural mutation caught but not by the T3 assert"
                cat "$scratch/mut2.log"
                exit 1
              }
              touch $out
            '';

        # Standing fixture test for .githooks/commit-msg (the 72-char
        # subject contract, whose 7 verification fixtures died with its
        # authoring session 2026-09-28). Proves the inclusive 72/73
        # boundary, comment-scaffold skipping, both merge exemptions,
        # and the multibyte ${#} locale semantics under LC_ALL=C — plus
        # a mutation negative (the 72 constant drifted must trip the
        # fixture's C2 assert).
        commit-msg-hook-selftest =
          pkgs.runCommand "commit-msg-hook-selftest"
            {
              nativeBuildInputs = [ pkgs.git ];
            }
            ''
              scratch=$(mktemp -d)
              cp ${root}/scripts/test-commit-msg-hook.sh "$scratch/test.sh"
              cp ${root}/.githooks/commit-msg "$scratch/real-hook"
              COMMIT_MSG_HOOK="$scratch/real-hook" bash "$scratch/test.sh"
              sed 's/-gt 72/-gt 999/' "$scratch/real-hook" > "$scratch/mutated-hook"
              if COMMIT_MSG_HOOK="$scratch/mutated-hook" bash "$scratch/test.sh" > "$scratch/mut.log" 2>&1; then
                echo "FAIL: mutated hook (limit drifted to 999) passed the fixture"
                cat "$scratch/mut.log"
                exit 1
              fi
              grep -q "C2" "$scratch/mut.log" || {
                echo "FAIL: mutation caught but not by the C2 assert"
                cat "$scratch/mut.log"
                exit 1
              }
              touch $out
            '';

        # The post-deploy pressure verdicts must never call a storm
        # healthy (2026-09-02: PASS at memory PSI avg10 48-77% during
        # the evening storm). Fixture-driven through the SAME
        # scripts/lib/pressure-report.sh post-deploy-check.sh sources.
        post-deploy-pressure-selftest = pkgs.runCommand "post-deploy-pressure-selftest" { } ''
          scratch=$(mktemp -d)
          mkdir -p "$scratch/scripts/lib"
          cp ${root}/scripts/test-post-deploy-pressure.sh "$scratch/scripts/test-post-deploy-pressure.sh"
          cp ${root}/scripts/lib/pressure-report.sh "$scratch/scripts/lib/pressure-report.sh"
          ${pkgs.bash}/bin/bash "$scratch/scripts/test-post-deploy-pressure.sh"
          touch $out
        '';

        # The §17 memory-throttle sweep must never go silent (the
        # llama-chat class: 46k throttle events, zero alerts). Fixture-
        # driven through the SAME scripts/lib/memory-throttle-sweep.sh
        # post-deploy-check.sh sources (never a drifted copy).
        post-deploy-memory-throttle-selftest = pkgs.runCommand "post-deploy-memory-throttle-selftest" { } ''
          scratch=$(mktemp -d)
          mkdir -p "$scratch/scripts/lib"
          cp ${root}/scripts/test-post-deploy-memory-throttle.sh "$scratch/scripts/test-post-deploy-memory-throttle.sh"
          cp ${root}/scripts/lib/memory-throttle-sweep.sh "$scratch/scripts/lib/memory-throttle-sweep.sh"
          ${pkgs.bash}/bin/bash "$scratch/scripts/test-post-deploy-memory-throttle.sh"
          touch $out
        '';

        # The §29 display telemetry verdicts must never go quiet (two
        # deploys of 2026-12-14/15 passed with the sampler's data path dead:
        # a watchdog kill loop, an i2c bus it could not open, a template
        # that fails at render). Fixture-driven through the SAME
        # scripts/lib/display-telemetry-probe.sh post-deploy-check.sh
        # sources, with wiring pins on the battery and a mutation leg.
        post-deploy-display-telemetry-selftest =
          pkgs.runCommand "post-deploy-display-telemetry-selftest"
            {
              # jq: the sleep tick's verdict reads the API's reply with it.
              nativeBuildInputs = [
                pkgs.jq
                pkgs.python3
              ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/scripts/lib"
              cp ${root}/scripts/test-post-deploy-display-telemetry.sh "$scratch/scripts/test-post-deploy-display-telemetry.sh"
              cp ${root}/scripts/lib/display-telemetry-probe.sh "$scratch/scripts/lib/display-telemetry-probe.sh"
              cp ${root}/scripts/post-deploy-check.sh "$scratch/scripts/post-deploy-check.sh"
              ${pkgs.bash}/bin/bash "$scratch/scripts/test-post-deploy-display-telemetry.sh"
              touch $out
            '';

        # Post-deploy §32 (scripts/lib/home-assistant-dashboards-probe.sh):
        # the dashboards of Home Assistant that are files, and what the
        # Airspace card needs. The Airspace dashboard opened empty for a
        # week behind a file no step linked into the state directory
        # (2026-12-22 to 2026-12-29): the shapes of that class are fixtures
        # of scripts/test-post-deploy-home-assistant-dashboards.sh, beside
        # the card's own reads and the section's wiring in the battery.
        # coreutils: the link reads (test, readlink, mktemp); jq: the port
        # lookup; python3: the configuration's dashboards and the verdict
        # table.
        post-deploy-home-assistant-dashboards-selftest =
          pkgs.runCommand "post-deploy-home-assistant-dashboards-selftest"
            {
              nativeBuildInputs = [
                pkgs.coreutils
                pkgs.jq
                pkgs.python3
              ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/scripts/lib"
              cp ${root}/scripts/test-post-deploy-home-assistant-dashboards.sh "$scratch/scripts/test-post-deploy-home-assistant-dashboards.sh"
              cp ${root}/scripts/lib/home-assistant-dashboards-probe.sh "$scratch/scripts/lib/home-assistant-dashboards-probe.sh"
              cp ${root}/scripts/post-deploy-check.sh "$scratch/scripts/post-deploy-check.sh"
              ${pkgs.bash}/bin/bash "$scratch/scripts/test-post-deploy-home-assistant-dashboards.sh"
              touch $out
            '';

        # The desk witness of the Home Assistant sleep detection: the built
        # wrapper, with the stand-in of
        # tests/fixtures/home-assistant-desk-activity in place of its
        # libinput, under a PATH that holds nothing else (its first run in
        # the real unit died on mv, 2026-12-20, while the script passed on a
        # host). Two mutation legs plant the defects the test must see: a
        # device added counting as input, and a heartbeat that stands still.
        # An anchor that no longer exists leaves a mutant equal to the
        # script, which passes the test, and that fails its leg.
        home-assistant-desk-activity-selftest =
          let
            witnessHelper = root + "/modules/nixos/services/_home-assistant-desk-activity.nix";
            standIn = pkgs.runCommand "desk-activity-stand-in" { } ''
              mkdir -p $out/bin
              cp ${root}/tests/fixtures/home-assistant-desk-activity/libinput $out/bin/libinput
              substituteInPlace $out/bin/libinput \
                --replace-fail "#!/@bash@" "#!${pkgs.bash}/bin/bash"
              chmod 0755 $out/bin/libinput
            '';
            withStandIn =
              text:
              import witnessHelper {
                inherit pkgs text;
                libinput = standIn;
              };
            text = builtins.readFile (root + "/modules/nixos/services/home-assistant-desk-activity.sh");
            mutants = {
              # A device added or removed counts as input.
              device-added =
                builtins.replaceStrings
                  [ "POINTER_[A-Z_]+|KEYBOARD_KEY" ]
                  [
                    "POINTER_[A-Z_]+|DEVICE_[A-Z_]+|KEYBOARD_KEY"
                  ]
                  text;
              # The file is rewritten only when input arrives. The variable
              # stays read (a mutant the wrapper's own lint refuses builds
              # nothing to test), but the heartbeat can never fall due.
              no-heartbeat =
                builtins.replaceStrings
                  [
                    "now - held_at >= heartbeat"
                  ]
                  [ "now - held_at >= heartbeat + 1000000" ]
                  text;
            };
            # Which check sees a mutant depends on timing: a device that
            # counts as input is read at the first check or, when its
            # publish came a second late, where the pointer move should have
            # opened the burst. Either text is the mutant's own reason.
            mustFailWith = {
              device-added = "devices added read as input|the first input did not open the burst";
              no-heartbeat = "the heartbeat stood still";
            };
            mutationLegs = pkgs.lib.mapAttrsToList (
              name: mutantText:
              let
                mutant = withStandIn mutantText;
              in
              ''
                if DESK_ACTIVITY_WRAPPED=${mutant} ${pkgs.bash}/bin/bash "$scratch/scripts/test-home-assistant-desk-activity.sh" > "$scratch/mutant-${name}.log" 2>&1; then
                  echo "the selftest passed the mutant ${name}" >&2
                  cat "$scratch/mutant-${name}.log" >&2
                  exit 1
                fi
                if ! grep -qE "${mustFailWith.${name}}" "$scratch/mutant-${name}.log"; then
                  echo "the mutant ${name} failed for another reason:" >&2
                  cat "$scratch/mutant-${name}.log" >&2
                  exit 1
                fi
              ''
            ) mutants;
          in
          pkgs.runCommand "home-assistant-desk-activity-selftest"
            {
              nativeBuildInputs = [
                pkgs.bash
                pkgs.coreutils
              ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/scripts"
              cp ${root}/scripts/test-home-assistant-desk-activity.sh "$scratch/scripts/"
              DESK_ACTIVITY_WRAPPED=${withStandIn text} ${pkgs.bash}/bin/bash "$scratch/scripts/test-home-assistant-desk-activity.sh"
              # The mutation legs: each planted defect must fail the test,
              # and for its own reason.
              ${pkgs.lib.concatStringsSep "\n" mutationLegs}
              touch $out
            '';

        # The §30 Hydra CI verdicts (the server, both listeners, the
        # evaluator's journal and mount namespace, the gauges file, the
        # dump): the first night of the service passed with a jobset that
        # failed every evaluation, and the first dump run left empty files.
        # Fixture-driven through the SAME scripts/lib/hydra-probe.sh
        # post-deploy-check.sh sources, with wiring pins on the battery and
        # the manifest loader, the section-only runner end to end, and two
        # mutation legs.
        post-deploy-hydra-selftest =
          pkgs.runCommand "post-deploy-hydra-selftest"
            {
              # The end-to-end leg runs the real entry point: the manifest
              # loader reads its file with jq, and the battery sources
              # lib/unit-enabled-probe.sh above its argument parsing. Both
              # belong in the sandbox, or that leg fails on the sandbox.
              nativeBuildInputs = [ pkgs.jq ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/scripts/lib"
              cp ${root}/scripts/test-post-deploy-hydra.sh "$scratch/scripts/test-post-deploy-hydra.sh"
              cp ${root}/scripts/lib/hydra-probe.sh "$scratch/scripts/lib/hydra-probe.sh"
              cp ${root}/scripts/lib/integration-manifest-loader.sh "$scratch/scripts/lib/integration-manifest-loader.sh"
              cp ${root}/scripts/lib/unit-enabled-probe.sh "$scratch/scripts/lib/unit-enabled-probe.sh"
              cp ${root}/scripts/post-deploy-check.sh "$scratch/scripts/post-deploy-check.sh"
              ${pkgs.bash}/bin/bash "$scratch/scripts/test-post-deploy-hydra.sh"
              touch $out
            '';

        # The bank-sync sync-state verdict of the post-deploy battery: a
        # deploy does not restart the unit, so the since-start error counter
        # must not decide; one storm-time SQLITE_BUSY failed every deploy of
        # 2026-12-16 until the verdict read the live state.
        bank-sync-sync-state-selftest =
          pkgs.runCommand "bank-sync-sync-state-selftest"
            {
              nativeBuildInputs = [
                pkgs.coreutils
                pkgs.gnused
                pkgs.gnugrep
              ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/scripts/lib"
              cp ${root}/scripts/test-bank-sync-sync-state.sh "$scratch/scripts/"
              cp ${root}/scripts/lib/bank-sync-sync-state.sh "$scratch/scripts/lib/"
              ${pkgs.bash}/bin/bash "$scratch/scripts/test-bank-sync-sync-state.sh"
              touch $out
            '';

        # The gate and stamp of bank-sync-qonto-import (its ExecCondition
        # and ExecStartPost): the unit used to run inside every switch
        # transaction and met the restarting daemon in its startup preflight
        # (SQLITE_BUSY on the second file, 2026-12-19 23:43; 16 min until
        # its timeout at the 03:00 deploy of 2026-12-20). The fixtures drive
        # the exit codes systemd reads (1 skip, 0 run, 255 fail), the wait
        # for bank-sync.service, and the rule that a failure of the check
        # itself is never the skip code.
        bank-sync-qonto-import-gate-selftest =
          pkgs.runCommand "bank-sync-qonto-import-gate-selftest"
            {
              nativeBuildInputs = [
                pkgs.coreutils
                pkgs.gnugrep
              ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/scripts/lib"
              cp ${root}/scripts/test-bank-sync-qonto-import-gate.sh "$scratch/scripts/"
              cp ${root}/scripts/lib/bank-sync-qonto-import-gate.sh "$scratch/scripts/lib/"
              ${pkgs.bash}/bin/bash "$scratch/scripts/test-bank-sync-qonto-import-gate.sh"
              touch $out
            '';

        # The Health Hub line of the post-deploy battery: /readyz names
        # which remote fails and why. Until 2026-12-20 the battery printed
        # a bare 503 ("a remote is dark") and the reader fetched the body.
        healthhub-ready-detail-selftest =
          pkgs.runCommand "healthhub-ready-detail-selftest"
            {
              nativeBuildInputs = [
                pkgs.coreutils
                pkgs.jq
              ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/scripts/lib"
              cp ${root}/scripts/test-healthhub-ready-detail.sh "$scratch/scripts/"
              cp ${root}/scripts/lib/healthhub-ready-detail.sh "$scratch/scripts/lib/"
              ${pkgs.bash}/bin/bash "$scratch/scripts/test-healthhub-ready-detail.sh"
              touch $out
            '';

        # The verdict for a forward-auth vHost that answers an anonymous
        # request with a 4xx (pimsync 401, paperless-facts 404, each the
        # same on the backend's own port): a bare "unexpected status" WARN
        # on every deploy until 2026-12-20.
        auth-gateway-verdict-selftest =
          pkgs.runCommand "auth-gateway-verdict-selftest"
            {
              nativeBuildInputs = [ pkgs.coreutils ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/scripts/lib"
              cp ${root}/scripts/test-auth-gateway-verdict.sh "$scratch/scripts/"
              cp ${root}/scripts/lib/auth-gateway-verdict.sh "$scratch/scripts/lib/"
              ${pkgs.bash}/bin/bash "$scratch/scripts/test-auth-gateway-verdict.sh"
              touch $out
            '';

        # The cleanup ahead of NixOS' binsh activation snippet: a stale
        # directory at /.bin.tmp made the snippet fail at every switch of
        # evo-x2 from 2026-12-19 01:37 to 2026-12-20 (the link landed
        # inside the directory and the mv failed). The fixtures pin what
        # goes (symlinks only), what stays (anything else, named) and that
        # the cleanup itself never fails the activation.
        binsh-stale-tmp-selftest =
          pkgs.runCommand "binsh-stale-tmp-selftest"
            {
              nativeBuildInputs = [
                pkgs.coreutils
                pkgs.findutils
              ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/scripts/lib"
              cp ${root}/scripts/test-binsh-stale-tmp.sh "$scratch/scripts/"
              cp ${root}/scripts/lib/binsh-stale-tmp.sh "$scratch/scripts/lib/"
              ${pkgs.bash}/bin/bash "$scratch/scripts/test-binsh-stale-tmp.sh"
              touch $out
            '';

        # The legacy lint-cache trim of buildcache-gc (its root
        # ExecStartPre): inside the unit's read-only sandbox the same trim
        # only wrote about 17,500 `cannot delete` lines per run into the
        # journal (the post-deploy service-sanity FAIL of each deploy that
        # ran the unit) and reclaimed nothing. The fixtures pin the 7-day
        # gate, the emptied directories that go with it, and that a
        # directory the trim cannot read costs a line, never the gc.
        buildcache-gc-legacy-trim-selftest =
          pkgs.runCommand "buildcache-gc-legacy-trim-selftest"
            {
              nativeBuildInputs = [
                pkgs.coreutils
                pkgs.findutils
              ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/scripts/lib"
              cp ${root}/scripts/test-buildcache-gc-legacy-trim.sh "$scratch/scripts/"
              cp ${root}/scripts/lib/buildcache-gc-legacy-trim.sh "$scratch/scripts/lib/"
              ${pkgs.bash}/bin/bash "$scratch/scripts/test-buildcache-gc-legacy-trim.sh"
              touch $out
            '';

        # The §9 port gate of the pre-deploy battery: a port of the
        # to-be-deployed registry must be free or held by a unit a
        # configuration declares. On 2026-12-19 paperless-facts met a
        # transient trial unit on its port at its first activation, and the
        # old §9 (a SearXNG-only probe naming options this tree does not
        # set) printed nothing. The fixtures pin the verdicts (declared,
        # transient, login session, no unit, allowed, socket unit, an owner
        # the user cannot see), the privileged re-read, the run's summary
        # and the wrapper's `set -Eeuo pipefail` discipline.
        pre-deploy-port-gate-selftest =
          pkgs.runCommand "pre-deploy-port-gate-selftest"
            {
              nativeBuildInputs = [
                pkgs.coreutils
                pkgs.gnugrep
                pkgs.gawk
                pkgs.jq
              ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/scripts/lib"
              cp ${root}/scripts/test-pre-deploy-port-gate.sh "$scratch/scripts/"
              cp ${root}/scripts/lib/port-gate.sh "$scratch/scripts/lib/"
              ${pkgs.bash}/bin/bash "$scratch/scripts/test-pre-deploy-port-gate.sh"
              touch $out
            '';

        # Step 1c's tree-distance line (scripts/lib/tree-distance-gate.sh):
        # how far a detached deploy tree is behind master, and how old its
        # commit is. Generation 1080 was switched from a worktree frozen ten
        # hours earlier (2026-12-22), and step 1c said nothing about master.
        # The legs answer git from a fixture (a detached worktree, a branch,
        # a copy, no master ref, a commit that cannot be dated, one dated in
        # the future), read the line and its WARN under the wrapper's
        # discipline, pin the battery's wiring and fail on three planted
        # defects. The battery is copied for the wiring leg alone.
        pre-deploy-tree-distance-selftest =
          pkgs.runCommand "pre-deploy-tree-distance-selftest"
            {
              nativeBuildInputs = [
                pkgs.coreutils
                pkgs.gnugrep
                pkgs.gnused
                pkgs.gawk
                pkgs.diffutils
              ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/scripts/lib"
              cp ${root}/scripts/test-pre-deploy-tree-distance.sh "$scratch/scripts/"
              cp ${root}/scripts/pre-deploy-check.sh "$scratch/scripts/"
              cp ${root}/scripts/lib/tree-distance-gate.sh "$scratch/scripts/lib/"
              ${pkgs.bash}/bin/bash "$scratch/scripts/test-pre-deploy-tree-distance.sh"
              touch $out
            '';

        # Section 8's chunk-headroom line (scripts/lib/disk-headroom-gate.sh):
        # the unallocated space of the root and of the filesystem that holds
        # the nix store. On 2027-01-01 the root had 1.00 MiB of it while
        # 4.5 GiB were free inside its chunks, and section 8, which reads
        # free bytes, passed. The legs answer btrfs and df from stubs (under
        # and over the floor, the store on its own filesystem and on the
        # root, a command missing, failing or saying nothing usable, the
        # floor itself and one KiB under it, four units, a caller's floor),
        # pin the battery's wiring and fail on two planted defects. The
        # battery is copied for the wiring leg alone.
        pre-deploy-disk-headroom-selftest =
          pkgs.runCommand "pre-deploy-disk-headroom-selftest"
            {
              nativeBuildInputs = [
                pkgs.coreutils
                pkgs.gnugrep
                pkgs.gnused
                pkgs.gawk
                pkgs.diffutils
              ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/scripts/lib"
              cp ${root}/scripts/test-pre-deploy-disk-headroom.sh "$scratch/scripts/"
              cp ${root}/scripts/pre-deploy-check.sh "$scratch/scripts/"
              cp ${root}/scripts/lib/disk-headroom-gate.sh "$scratch/scripts/lib/"
              ${pkgs.bash}/bin/bash "$scratch/scripts/test-pre-deploy-disk-headroom.sh"
              touch $out
            '';

        # The write-ahead log trim of the media-atlas hub
        # (scripts/media-atlas-wal-trim.sh, the body of
        # media-atlas-wal-trim.service): atlas.db-wal reached 8.76 GiB on
        # 2026-12-24 and 8.59 GiB on 2027-01-01, and nothing shrank it
        # between two hub starts. The legs answer sqlite3 and stat from
        # stubs (no log, under the threshold, truncated, busy, a database
        # that cannot be opened, a caller's threshold and timeout), pin the
        # module's wiring and fail on three planted defects. The module is
        # copied for the wiring leg alone.
        media-atlas-wal-trim-selftest =
          pkgs.runCommand "media-atlas-wal-trim-selftest"
            {
              nativeBuildInputs = [
                pkgs.coreutils
                pkgs.gnugrep
                pkgs.gnused
                pkgs.diffutils
              ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/scripts" "$scratch/modules/nixos/services"
              cp ${root}/scripts/test-media-atlas-wal-trim.sh "$scratch/scripts/"
              cp ${root}/scripts/media-atlas-wal-trim.sh "$scratch/scripts/"
              cp ${root}/modules/nixos/services/media-atlas.nix "$scratch/modules/nixos/services/"
              ${pkgs.bash}/bin/bash "$scratch/scripts/test-media-atlas-wal-trim.sh"
              touch $out
            '';

        # 2027-01-01: the emergency reserve is made in /var/tmp, a nested
        # subvolume that no snapshot of @ holds. Until generation 1108 the
        # file lay at /btrfs-emergency-reserve, inside @: every daily
        # snapshot pinned it, and truncated at 06:39 with the root at 1.00
        # MiB unallocated it returned nothing. The unit's own script, built
        # (the build runs shellcheck on it): it makes the file, reports one
        # that is present, makes a spent one (truncated to 0 bytes, which is
        # how it is spent) whole again and refuses without the headroom it
        # asks; two planted defects must fail those legs.
        btrfs-emergency-reserve-selftest =
          let
            script = inputs.self.nixosConfigurations.evo-x2.config.systemd.services.btrfs-emergency-reserve.serviceConfig.ExecStart;
          in
          pkgs.runCommand "btrfs-emergency-reserve-selftest"
            {
              nativeBuildInputs = [
                pkgs.coreutils
                pkgs.gnused
                pkgs.util-linux
              ];
              inherit script;
            }
            ''
              scratch=$(mktemp -d)
              cp ${root}/scripts/test-btrfs-emergency-reserve.sh "$scratch/"
              ${pkgs.bash}/bin/bash "$scratch/test-btrfs-emergency-reserve.sh" "$script" "$scratch/work"
              touch $out
            '';

        # 2027-01-01: a failed configuration evaluation in the deploy
        # battery printed seven lines after nix's first "error", all trace
        # frames: three batteries of that day ended "evaluation failed" with
        # no cause shown. The printer keeps the text from the last "error"
        # line to the end of the file, twelve lines at most, the cause last.
        # The function is read out of the script and run on fixtures.
        pre-deploy-eval-failed-selftest = pkgs.runCommand "pre-deploy-eval-failed-selftest"
          {
            nativeBuildInputs = [
              pkgs.coreutils
              pkgs.gnugrep
              pkgs.gnused
              pkgs.gawk
            ];
          }
          ''
            scratch=$(mktemp -d)
            cp ${root}/scripts/test-pre-deploy-eval-failed.sh "$scratch/"
            cp ${root}/scripts/pre-deploy-check.sh "$scratch/"
            ${pkgs.bash}/bin/bash "$scratch/test-pre-deploy-eval-failed.sh" "$scratch/pre-deploy-check.sh" "$scratch/work"
            touch $out
          '';

        # The polkit agent verdict of the collector, deploy.sh's heal and the
        # post-deploy battery: the session-bus name probe it replaced could
        # not pass (libpolkit-agent takes no session-bus name: 19 FAIL, 3 SKIP,
        # 0 PASS through a registered agent), and the heal built on it
        # restarted a healthy polkitd at every deploy with a desktop.
        polkit-agent-selftest =
          pkgs.runCommand "polkit-agent-selftest"
            {
              nativeBuildInputs = [
                pkgs.coreutils
                pkgs.gnused
                pkgs.gnugrep
              ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/scripts/lib" "$scratch/modules/nixos/desktop"
              cp ${root}/scripts/test-polkit-agent.sh "$scratch/scripts/"
              cp ${root}/scripts/lib/polkit-agent.sh "$scratch/scripts/lib/"
              cp ${root}/scripts/deploy.sh "$scratch/scripts/"
              cp ${root}/modules/nixos/desktop/niri-config.nix "$scratch/modules/nixos/desktop/"
              ${pkgs.bash}/bin/bash "$scratch/scripts/test-polkit-agent.sh"
              touch $out
            '';

        # A journal read that finds nothing must never end the post-deploy
        # battery: journalctl --grep exits 1 on no match, and under errexit
        # six deploys of 2026-12-15 stopped at the cvagent leg, before §25
        # to §29. Pins the guard on every journal capture of the battery and
        # its libs, with the trap and a mutation leg.
        post-deploy-journal-reads-selftest =
          pkgs.runCommand "post-deploy-journal-reads-selftest"
            {
              nativeBuildInputs = [
                pkgs.coreutils
                pkgs.gnused
                pkgs.gnugrep
              ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/scripts"
              cp ${root}/scripts/test-post-deploy-journal-reads.sh "$scratch/scripts/"
              cp ${root}/scripts/post-deploy-check.sh "$scratch/scripts/"
              cp -r ${root}/scripts/lib "$scratch/scripts/lib"
              ${pkgs.bash}/bin/bash "$scratch/scripts/test-post-deploy-journal-reads.sh"
              touch $out
            '';

        # §33 bank-sync mesh seam fixture selftest (2027-01-02): refused NATS
        # JetStream publishes are logged only in bank-sync's journal and never
        # surface in /metrics. Runs the SAME scripts/lib/bank-sync-mesh-seam.sh
        # post-deploy-check.sh sources across four fixed journal shapes (clean
        # cycle, single publish failure, empty journal WARN, newer shape with
        # skipped=/bytes=/max_payload=) plus deduplication and battery wiring.
        post-deploy-bank-sync-mesh-selftest =
          pkgs.runCommand "post-deploy-bank-sync-mesh-selftest"
            {
              nativeBuildInputs = [
                pkgs.bash
                pkgs.coreutils
                pkgs.gawk
                pkgs.gnugrep
                pkgs.gnused
              ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/scripts/lib"
              cp ${root}/scripts/test-post-deploy-bank-sync-mesh.sh "$scratch/scripts/"
              cp ${root}/scripts/post-deploy-check.sh "$scratch/scripts/"
              cp ${root}/scripts/lib/bank-sync-mesh-seam.sh "$scratch/scripts/lib/"
              ${pkgs.bash}/bin/bash "$scratch/scripts/test-post-deploy-bank-sync-mesh.sh"
              touch $out
            '';

        # archive-corpus-tree fixture selftest (2026-12-31): the REAL corpus
        # reconciler against a stub curl on a fixture tree. Pins the dry run
        # (plan lines, no writes), the upload form and token secrecy, the
        # state file, --tag-existing, --link, the statement ledger, --limit.
        archive-corpus-tree-selftest =
          pkgs.runCommand "archive-corpus-tree-selftest"
            {
              nativeBuildInputs = [
                pkgs.bash
                pkgs.coreutils
                pkgs.findutils
                pkgs.gnused
                pkgs.gnugrep
                pkgs.gawk
                pkgs.jq
                pkgs.sqlite
              ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/scripts"
              cp ${root}/scripts/test-archive-corpus-tree.sh "$scratch/scripts/"
              cp ${root}/scripts/archive-corpus-tree.sh "$scratch/scripts/"
              ${pkgs.bash}/bin/bash "$scratch/scripts/test-archive-corpus-tree.sh"
              touch $out
            '';

        # The rollback gate of the deploy script (2026-12-23): a worktree
        # frozen the day before displaced generation 1083 for 42 minutes,
        # and no line of the deploy named it. Runs the gate on a real git
        # repository against a stand-in of the system root, under the deploy
        # script's own shell options, with two mutation legs.
        rollback-gate-selftest =
          pkgs.runCommand "rollback-gate-selftest"
            {
              nativeBuildInputs = [
                pkgs.bash
                pkgs.coreutils
                pkgs.diffutils
                pkgs.git
                pkgs.gnugrep
                pkgs.gnused
              ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/scripts/lib"
              cp ${root}/scripts/test-rollback-gate.sh "$scratch/scripts/"
              cp ${root}/scripts/lib/rollback-gate.sh "$scratch/scripts/lib/"
              ${pkgs.bash}/bin/bash "$scratch/scripts/test-rollback-gate.sh"
              touch $out
            '';

        # §31 of the post-deploy battery must never go quiet: a timer
        # stopped by hand outlives its reason, because a switch restarts
        # only the units whose text changed (the watch of the television's
        # boot hook stayed off from 2026-12-22 07:21 while its fix was in
        # the tree at 08:09; the laptop's runner watch lost ten hours the
        # same way on 2026-12-19). Drives the SAME
        # scripts/lib/wanted-timers-probe.sh post-deploy-check.sh sources,
        # with wiring pins on the battery, the pure verdict table, a fake
        # systemd tree through stand-ins for systemctl and journalctl, and
        # a mutation leg.
        post-deploy-wanted-timers-selftest =
          pkgs.runCommand "post-deploy-wanted-timers-selftest"
            {
              nativeBuildInputs = [
                pkgs.coreutils
                pkgs.findutils
                pkgs.gnugrep
                pkgs.gnused
                pkgs.gawk
              ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/scripts/lib"
              cp ${root}/scripts/test-post-deploy-wanted-timers.sh "$scratch/scripts/test-post-deploy-wanted-timers.sh"
              cp ${root}/scripts/lib/wanted-timers-probe.sh "$scratch/scripts/lib/wanted-timers-probe.sh"
              cp ${root}/scripts/post-deploy-check.sh "$scratch/scripts/post-deploy-check.sh"
              ${pkgs.bash}/bin/bash "$scratch/scripts/test-post-deploy-wanted-timers.sh"
              touch $out
            '';

        # The PSI emitter's percent semantics must never drift back to
        # fractions (the T4 class: /proc/pressure speaks PERCENT, a 0.50
        # fraction threshold stood red for 8 days; 2026-11-12 fixture).
        # Drives the REAL collector body extracted from the staged module
        # (never a hand-copied twin) with kernel-shaped pressure fixtures,
        # strict-`>` boundary cases on both io bars, the disk-corroborated
        # alert path (live-mutating io_ticks fixture), and a threshold-
        # regression mutation leg proving every alert/warning leg is live.
        psi-percent-semantics-selftest = pkgs.runCommand "psi-percent-semantics-selftest" { } ''
          ${pkgs.bash}/bin/bash ${root}/scripts/test-psi-percent-semantics.sh ${root}/modules/nixos/services/_signoz-metrics.nix
          touch $out
        '';

        # The textfile_collectors tmpfile janitor (R *.prom.* 1d) must stay
        # glob-anchored: a one-character drift toward `*prom*` would delete
        # REAL metrics at the daily clean pass (the 2026-11-14 census: ~60
        # dead-writer mktemp leaks in the sticky dir). Fixture-pins the REAL
        # rule (extracted from the staged module) through systemd-tmpfiles:
        # remove-mode glob immunity for a 2d-old real .prom, clean-mode age
        # gate (fresh orphan survives 1d, dies at 0 — fixture ctimes are
        # unforgeable unprivileged, so the >1d positive leg is asserted
        # mechanism-side), and an age-leg mutation check. 2026-11-16.
        prom-tmp-janitor-selftest =
          # The check RUNS the real systemd-tmpfiles binary, so it can only
          # exist where systemd exists: a darwin eval of pkgs.systemd throws
          # ("Refusing to evaluate ... not available on the requested
          # hostPlatform"), breaking the WHOLE aarch64-darwin leg of
          # `nix flake check --all-systems` (the pre-commit hook's walk).
          # On darwin the attr stays present as a named no-op so the check
          # name set is stable across systems. 2026-11-16.
          if pkgs.stdenv.hostPlatform.isLinux then
            pkgs.runCommand "prom-tmp-janitor-selftest" { } ''
              PATH=${pkgs.systemd}/bin:$PATH ${pkgs.bash}/bin/bash ${root}/scripts/test-prom-tmp-janitor.sh ${root}/modules/nixos/services/_signoz-metrics.nix
              touch $out
            ''
          else
            pkgs.runCommand "prom-tmp-janitor-selftest-linux-only-noop" { } ''
              echo "skipped: runs the real systemd-tmpfiles, linux-only" > $out
            '';

        # The system-health freshness composites (memory-guard / niri /
        # thermal-guard / psi) are the ONLY collector-death detector their
        # Gatus consumers have (node_exporter serves a frozen textfile
        # forever); all four shipped fixture-less — the thermal sibling was
        # hand-tested at three states during the 2026-10-19 stability trio,
        # the rest never. Pins the REAL mtime-composite blocks (extracted
        # from the staged module, ${textfileDir} seam run as a shell var)
        # across fresh / 300s-inclusive boundary / 301s / stale / missing /
        # future-mtime (clock-skew) states, plus gauge-name and budget
        # wiring pins. 2026-11-16.
        system-health-freshness-selftest = pkgs.runCommand "system-health-freshness-selftest" { } ''
          ${pkgs.bash}/bin/bash ${root}/scripts/test-system-health-freshness.sh ${root}/modules/nixos/services/system-health.nix
          touch $out
        '';

        # The kernel memcg-OOM walk of the system-health collector failed
        # its Gatus check on every IO-storm timeout: journalctl's fixed
        # cold read (all ~100 journal files, an index probe in each) does
        # not fit the walk's 30s budget, 229 of 4905 runs timed out in 7.4
        # days and each one failed the check (2026-12-11). A timed-out scan now
        # replays the last completed capture while it is younger than
        # MEMCG_OOM_MAX_STALE; everything else keeps failing closed. Pins
        # the REAL functions and consume block extracted from the staged
        # module across the replay, budget-boundary, unusable-capture and
        # non-timeout legs, plus two mutation legs and the wiring pins.
        system-health-memcg-oom-selftest = pkgs.runCommand "system-health-memcg-oom-selftest" { } ''
          ${pkgs.bash}/bin/bash ${root}/scripts/test-system-health-memcg-oom.sh ${root}/modules/nixos/services/system-health.nix
          touch $out
        '';

        # The journald staleness consume of the system-health collector
        # (2026-12-20): journald has no self-monitoring, and on 2026-08-18
        # it froze for hours with zero alerts. The collector reads the
        # newest journal entry each sweep and derives system_journal_stale
        # from its age; a FAILED read replays the last completed reading
        # while it is younger than its budget (the memcg-oom lesson: a
        # check that fails on its own IO-storm timeout pages on every
        # storm) and fails closed only past it. Pins the REAL functions
        # extracted from the staged module across the completed-read,
        # boundary, replay, budget-edge, unusable-reading and answer-shape
        # legs, four mutation legs and the wiring pins.
        system-health-journal-staleness-selftest =
          pkgs.runCommand "system-health-journal-staleness-selftest" { }
            ''
              ${pkgs.bash}/bin/bash ${root}/scripts/test-system-health-journal-staleness.sh ${root}/modules/nixos/services/system-health.nix
              touch $out
            '';

        # The cause line of the failure toast (2026-12-23): the hook watch of
        # the television failed 127 runs in twenty hours, and the 22 toasts
        # shown said "failed" and the unit's name. The real functions are
        # extracted from platforms/nixos/system/scheduled-tasks.nix and driven
        # under set -euo pipefail with journalctl and systemctl answered by
        # fixtures: which line is the cause, systemd's own lines never, a
        # secret masked by the fleet's one redaction program, no line without
        # that program, eleven wiring pins, four mutation legs. The real unit
        # in a VM: checks.x86_64-linux.notify-failure-cause-vm.
        notify-failure-cause-selftest = pkgs.runCommand "notify-failure-cause-selftest" { } ''
          ${pkgs.bash}/bin/bash ${root}/scripts/test-notify-failure-cause.sh ${root}/platforms/nixos/system/scheduled-tasks.nix ${inputs.crush-config}/hooks/redact.sed
          touch $out
        '';

        # The chronic-red SQL (system-health's GATUS_CHRONIC_RED query) was
        # fixture-verified 2026-11-09 only in an ephemeral ~/.cache run with
        # bare "YYYY-MM-DD HH:MM:SS" timestamps — never the format gatus
        # actually writes (source-verified 2026-11-23: modernc.org/sqlite
        # default = time.Time.String() over result.Timestamp.UTC(), no
        # _time_format DSN). Builds a REAL sqlite db from the gatus v5.38.0
        # schema, re-runs the 3 states + both window mutations + both
        # datetime boundaries in the REAL wire format, and trips on a gatus
        # bump that changes the driver/write format (binary layout pin).
        # Depends on pkgs.gatus, so any gatus bump re-runs it. 2026-11-23.
        gatus-chronic-red-sql-selftest = pkgs.runCommand "gatus-chronic-red-sql-selftest" { } ''
          PATH=${pkgs.sqlite}/bin:$PATH ${pkgs.bash}/bin/bash ${root}/scripts/test-gatus-chronic-red-sql.sh ${root}/modules/nixos/services/system-health.nix ${pkgs.gatus}
          touch $out
        '';

        # The §18 service-sanity sweep must never go silent (the
        # DiscordSync class: 121% CPU + ~640 journal lines/min for hours,
        # every liveness gate green). Fixture-driven through the SAME
        # scripts/lib/service-sanity-sweep.sh post-deploy-check.sh sources.
        post-deploy-service-sanity-selftest = pkgs.runCommand "post-deploy-service-sanity-selftest" { } ''
          scratch=$(mktemp -d)
          mkdir -p "$scratch/scripts/lib"
          cp ${root}/scripts/test-post-deploy-service-sanity.sh "$scratch/scripts/test-post-deploy-service-sanity.sh"
          cp ${root}/scripts/lib/service-sanity-sweep.sh "$scratch/scripts/lib/service-sanity-sweep.sh"
          PATH=${pkgs.jq}/bin:$PATH ${pkgs.bash}/bin/bash "$scratch/scripts/test-post-deploy-service-sanity.sh"
          touch $out
        '';

        # The standing-failure count of the battery's summary (2026-12-27):
        # the fail baseline is loud once per failure, so llama-embeddings read
        # "matches the previous run's baseline" for ten batteries in a row.
        # Runs the SAME scripts/lib/smoke-fail-streaks.sh post-deploy-check.sh
        # sources, and the battery's real summary block (extracted from
        # scripts/post-deploy-check.sh, never copied) through four batteries.
        post-deploy-standing-fails-selftest = pkgs.runCommand "post-deploy-standing-fails-selftest" { } ''
          scratch=$(mktemp -d)
          mkdir -p "$scratch/scripts/lib"
          cp ${root}/scripts/test-post-deploy-standing-fails.sh "$scratch/scripts/test-post-deploy-standing-fails.sh"
          cp ${root}/scripts/lib/smoke-fail-streaks.sh "$scratch/scripts/lib/smoke-fail-streaks.sh"
          cp ${root}/scripts/post-deploy-check.sh "$scratch/scripts/post-deploy-check.sh"
          PATH=${pkgs.coreutils}/bin:${pkgs.bash}/bin:$PATH bash "$scratch/scripts/test-post-deploy-standing-fails.sh"
          touch $out
        '';

        # scripts/verify-deployment.sh reads Gatus's certificate checks from
        # the store: its probe of the status API was answered 401 on every run
        # (the route is gated by the sign-in), a FAIL that hid the state it
        # stood for. Runs the SAME scripts/lib/gatus-store.sh the script
        # sources (never a copy) against a scratch store, and pins the wiring.
        verify-deployment-gatus-selftest =
          pkgs.runCommand "verify-deployment-gatus-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                gnugrep
                sqlite
              ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/scripts/lib"
              cp ${root}/scripts/test-gatus-store.sh "$scratch/scripts/test-gatus-store.sh"
              cp ${root}/scripts/lib/gatus-store.sh "$scratch/scripts/lib/gatus-store.sh"
              cp ${root}/scripts/verify-deployment.sh "$scratch/scripts/verify-deployment.sh"
              bash "$scratch/scripts/test-gatus-store.sh"
              touch $out
            '';

        # The SigNoz dashboard drift verdict of post-deploy-check.sh must tell
        # an identical dashboard, one edited by hand, one the API does not
        # serve and a silent API apart: on 2026-11-26 the ai-meter dashboard
        # was updated by hand and sat ahead of the running generation's file
        # behind a green provisioner. Runs the SAME
        # scripts/lib/signoz-dashboards-drift.sh the checker sources (never a
        # drifted copy), plus a wiring pin.
        post-deploy-signoz-dashboards-selftest =
          pkgs.runCommand "post-deploy-signoz-dashboards-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                gnugrep
                jq
              ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/scripts/lib"
              cp ${root}/scripts/post-deploy-check.sh "$scratch/scripts/post-deploy-check.sh"
              cp ${root}/scripts/lib/signoz-dashboards-drift.sh "$scratch/scripts/lib/signoz-dashboards-drift.sh"
              cp ${root}/scripts/test-post-deploy-signoz-dashboards.sh "$scratch/scripts/test-post-deploy-signoz-dashboards.sh"
              bash "$scratch/scripts/test-post-deploy-signoz-dashboards.sh" "$scratch/scripts/post-deploy-check.sh"
              touch $out
            '';

        # The offsite-borg §13/§16 smoke verdicts BLOCK the go-live
        # deploy (and FAIL the post-deploy smoke); the blocks only fire
        # for real once services.offsite-borg.enable flips, so the
        # fixture is the ONLY pre-go-live exercise they get. Runs the
        # SAME scripts/lib/offsite-borg-smoke.sh the gates source
        # (never a drifted copy).
        offsite-borg-smoke-selftest =
          pkgs.runCommand "offsite-borg-smoke-selftest"
            {
              nativeBuildInputs = [ pkgs.jq ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/scripts/lib"
              cp ${root}/scripts/test-offsite-borg-smoke.sh "$scratch/scripts/test-offsite-borg-smoke.sh"
              cp ${root}/scripts/lib/offsite-borg-smoke.sh "$scratch/scripts/lib/offsite-borg-smoke.sh"
              ${pkgs.bash}/bin/bash "$scratch/scripts/test-offsite-borg-smoke.sh"
              touch $out
            '';

        # The storage-history §14/§19 smoke verdicts run on EVERY deploy
        # (the tier ships enabled, unlike the enable-gated offsite-borg);
        # the stale/never-worked/wiring-missing branches only occur for
        # real at the worst moment (first 04:20 window, detached pool,
        # config regression), so the fixture is the only cheap exercise
        # they get. Runs the SAME scripts/lib/storage-history-smoke.sh the
        # gates source (never a drifted copy).
        storage-history-smoke-selftest =
          pkgs.runCommand "storage-history-smoke-selftest"
            {
              nativeBuildInputs = [ pkgs.jq ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/scripts/lib"
              cp ${root}/scripts/test-storage-history-smoke.sh "$scratch/scripts/test-storage-history-smoke.sh"
              cp ${root}/scripts/lib/storage-history-smoke.sh "$scratch/scripts/lib/storage-history-smoke.sh"
              ${pkgs.bash}/bin/bash "$scratch/scripts/test-storage-history-smoke.sh"
              touch $out
            '';

        # Post-deploy §20 CRM OIDC readiness verdicts (extracted lib +
        # fixture, 2026-10-12 §b.2: the check shipped with only the PASS
        # branch live-exercised — the disabled→FAIL branch needs Pocket ID
        # actually down and the no-line→WARN branch a restart-looping unit,
        # so the fixture harness is the only cheap exercise those branches
        # get). Runs the SAME scripts/lib/crm-oidc-smoke.sh post-deploy
        # §20 sources (never a drifted copy).
        crm-oidc-smoke-selftest =
          pkgs.runCommand "crm-oidc-smoke-selftest"
            {
              nativeBuildInputs = [ ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/scripts/lib"
              cp ${root}/scripts/test-crm-oidc-smoke.sh "$scratch/scripts/test-crm-oidc-smoke.sh"
              cp ${root}/scripts/lib/crm-oidc-smoke.sh "$scratch/scripts/lib/crm-oidc-smoke.sh"
              ${pkgs.bash}/bin/bash "$scratch/scripts/test-crm-oidc-smoke.sh"
              touch $out
            '';

        # Fixture selftest for the pre-commit formatter memo
        # (scripts/lib/precommit-eval-cache.sh — sourced by the hook
        # and scripts/fmt-cached.sh, never a drifted copy). Proves the
        # safety model: module-edit insensitivity (the perf win),
        # flake.nix/lock/overlays/lib sensitivity, rename sensitivity,
        # unreadable-input MISS, GC'd-path MISS, non-store rejection,
        # and the PRECOMMIT_EVAL_CACHE=0 escape hatch.
        precommit-eval-cache-selftest =
          pkgs.runCommand "precommit-eval-cache-selftest"
            {
              nativeBuildInputs = [
                pkgs.git
                pkgs.nix
              ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/scripts/lib"
              cp ${root}/scripts/test-precommit-eval-cache.sh "$scratch/scripts/test-precommit-eval-cache.sh"
              cp ${root}/scripts/lib/precommit-eval-cache.sh "$scratch/scripts/lib/precommit-eval-cache.sh"
              ${pkgs.bash}/bin/bash "$scratch/scripts/test-precommit-eval-cache.sh"
              touch $out
            '';

        # Offsite-borg positive-path render guard (2026-09-24 queue:
        # persists the 2026-09-23 §a6 hand probe that otherwise had to
        # be re-run at every dispatch). Renders evo-x2 with
        # services.offsite-borg.enable = true and asserts the FOUR
        # go-live deliverables land on the job unit at EVAL time:
        # BE/6 IO tier (the ioTier.background mkForce intact — both a
        # dropped force and a re-collide-to-nixpkgs-idle fail), the
        # go-live tripwire ExecStartPre, the .last_success freshness
        # marker ExecStartPost, and the borg-env EnvironmentFile
        # (compared against the sops template's own .path, so drift on
        # either side fails). Pure eval — fires on every
        # `nix flake check`, including --no-build (asserts run when
        # the check attr is forced; deepSeq pattern of
        # disko-samsung-tlc). The priority-50 override is required:
        # configuration.nix sets enable = false as a PLAIN value
        # (status report 2026-09-23_10-05 §a6).
        offsite-borg-positive-render =
          let
            sys = inputs.self.nixosConfigurations.evo-x2.extendModules {
              modules = [
                {
                  services.offsite-borg.enable = lib.mkOverride 50 true;
                }
              ];
            };
            svc = sys.config.systemd.services.borgbackup-job-hetzner.serviceConfig;
            envTemplate = sys.config.sops.templates."borg-env".path;
            keyTemplate = sys.config.sops.templates."borg-ssh-key";
            # The job's environment (BORG_RSH among it) lands on the unit's
            # environment attrset; a serviceConfig.Environment line is the
            # other place it could render.
            jobUnit = sys.config.systemd.services.borgbackup-job-hetzner;
            borgRsh = jobUnit.environment.BORG_RSH or (toString svc.Environment);
            # Exec* lines render as a single string today; tolerate a
            # list in case nixpkgs' borgbackup module ever merges its
            # own Exec entries.
            execLines = x: if lib.isList x then lib.concatStringsSep "\n" x else toString x;
            renderGuards =
              assert svc.IOSchedulingClass == "best-effort";
              assert toString svc.IOSchedulingPriority == "6";
              assert lib.hasInfix "borg-offsite-golive-check" (execLines svc.ExecStartPre);
              # The key pre-flight must ride the same ExecStartPre (2026-11-25:
              # the job failed nine nights on an unloadable stored key with a
              # bare "invalid format"; this leg names the secret and the fix).
              assert lib.hasInfix "borg-offsite-key-check" (execLines svc.ExecStartPre);
              # The key file must be newline-terminated and the job must read
              # exactly that file: OpenSSH 10.6 refuses a private key whose
              # last line lacks the newline with the bare "invalid format"
              # (the stored value has none; every fire failed from go-live to
              # 2026-12-03 while a probe that re-added the newline passed).
              assert keyTemplate.path == "/run/secrets/borg_ssh_key";
              assert lib.hasSuffix "\n" keyTemplate.content;
              assert sys.config.sops.secrets.borg_ssh_key_raw.path != keyTemplate.path;
              assert lib.hasInfix "-i ${keyTemplate.path} " borgRsh;
              assert !lib.hasInfix "/run/secrets/borg_ssh_key_raw" borgRsh;
              # writeShellScript single-file drv: ExecStartPre must route to
              # the flat store file. lib.getExe AND lib.getExe' render
              # <file>/bin/<name>, which 203/EXECs every start (the nine-night
              # Nov 07-15 borg outage class).
              assert !lib.hasInfix "/bin/" (execLines svc.ExecStartPre);
              # oneshot: under any other type ExecStartPost runs at START and
              # a failed run still touches the freshness marker (2026-11-25:
              # two phantom-success markers, backup_ever_succeeded read 1 on a
              # job that never produced an archive).
              assert svc.Type == "oneshot";
              assert lib.hasInfix "/var/lib/borg-offsite/.last_success" (execLines svc.ExecStartPost);
              assert execLines svc.EnvironmentFile == envTemplate;
              assert lib.hasSuffix "borg-env" envTemplate;
              # A stable name in borg's locks: under the unit's PATH python's
              # uuid.getnode() finds no interface lister and returns a random
              # MAC per process, so borg's default host id (FQDN and MAC)
              # changed for every run, a lock left by an interrupted run read
              # as another host's, and ten nights ended in "Failed to
              # create/acquire the lock" (2026-12-13 to 12-22).
              assert (jobUnit.environment.BORG_HOST_ID or "") == sys.config.networking.hostName;
              true;
            offsiteBorg = sys.config.services.offsite-borg;
            # Every declared mount point under a backed-up path must be
            # excluded: borg crosses filesystem boundaries, and the
            # 2026-12-10 first seed walked into a disk mounted under the
            # home path. Recomputed from the host's own mounts, apart from
            # the module's assertion: the full assertion list is not forced
            # here (on the enabled shape it realizes the monitor365
            # prepared-source context, see borg-restore-drill-fixture in
            # fixtures-storage.nix).
            mountPoints =
              lib.attrNames sys.config.fileSystems ++ map (mount: mount.where) sys.config.systemd.mounts;
            mountsUnderPaths = lib.concatMap (
              path: lib.filter (mount: lib.hasPrefix (path + "/") mount) mountPoints
            ) offsiteBorg.paths;
            unexcludedMounts = lib.filter (
              mount:
              !lib.any (ex: mount == ex || lib.hasPrefix (ex + "/") mount) offsiteBorg.exclude
              && !lib.elem mount offsiteBorg.crossedMounts
            ) mountsUnderPaths;
            mustHold = condition: message: lib.throwIfNot condition message true;
            mountGuards = [
              (mustHold (unexcludedMounts == [ ])
                "offsite-borg-positive-render: mount points under a backed-up path are not excluded: ${toString unexcludedMounts}"
              )
              (mustHold (lib.all (mount: lib.elem mount offsiteBorg.exclude) [
                "/home/lars/tmp"
                "/home/lars/mnt"
              ]) "offsite-borg-positive-render: the mount-point excludes left the evo-x2 exclude list")
              (mustHold (lib.elem "--make-parent-dirs" (lib.splitString " " sys.config.services.borgbackup.jobs.hetzner.extraInitArgs)) "offsite-borg-positive-render: the evo-x2 job init lost --make-parent-dirs")
            ];
          in
          builtins.deepSeq
            [
              renderGuards
              mountGuards
            ]
            (
              pkgs.runCommand "offsite-borg-positive-render-check" { } ''
                echo "offsite-borg positive-path render OK (BE/6 + tripwire + marker + borg-env + newline-terminated key + init-parent + mount excludes)" > $out
              ''
            );

        # 2026-12-31: btrfs-gc-guard reads the filesystem of the job it
        # guards. It read "/" alone from its birth (2026-06-26), and after
        # the nix store moved to the Samsung (2026-09-07) that refused
        # nix-gc every night over the ROOT's chunk state (0 to 1 MiB
        # unallocated, 2026-12-22 to 31) instead of the store's own. Pure
        # eval: on evo-x2 /nix is its own filesystem, so the two store
        # units must pass it to the guard, and the two balance units must
        # keep the root (no argument). The expectation is read from the
        # host's fileSystems, not from the module's own derivation of it.
        btrfs-gc-guard-target-render =
          let
            sys = inputs.self.nixosConfigurations.evo-x2;
            line = name: sys.config.systemd.services.${name}.serviceConfig.ExecStartPre;
            execLines = x: if lib.isList x then lib.concatStringsSep "\n" x else toString x;
            storeFs = if sys.config.fileSystems ? "/nix" then "/nix" else "/";
            mustHold = condition: message: lib.throwIfNot condition message true;
            # The unit runs the guard and hands it the given filesystem.
            guardReads =
              name: fs:
              mustHold (lib.hasInfix "-btrfs-gc-guard/bin/btrfs-gc-guard" (execLines (line name))) "btrfs-gc-guard-target-render: ${name} does not run btrfs-gc-guard: ${execLines (line name)}"
              && mustHold (lib.hasSuffix " ${fs}" (execLines (line name))) "btrfs-gc-guard-target-render: ${name} hands btrfs-gc-guard ${lastWord (execLines (line name))}, not ${fs}: ${execLines (line name)}";
            lastWord =
              text: lib.last (lib.splitString " " (lib.strings.trim (lib.last (lib.splitString "\n" text))));
            guards = [
              (mustHold (
                storeFs == "/nix"
              ) "btrfs-gc-guard-target-render: /nix is no filesystem of its own on evo-x2, read ${storeFs}")
              (guardReads "nix-gc" storeFs)
              (guardReads "nix-build-cleanup" storeFs)
              (mustHold (lib.hasSuffix "/btrfs-gc-guard" (lib.last (lib.splitString "\n" (execLines (line "btrfs-balance-metadata"))))) "btrfs-gc-guard-target-render: the metadata balance balances the root but reads another filesystem: ${execLines (line "btrfs-balance-metadata")}")
              (mustHold (lib.hasSuffix "/btrfs-gc-guard" (lib.last (lib.splitString "\n" (execLines (line "btrfs-balance-data"))))) "btrfs-gc-guard-target-render: the data balance balances the root but reads another filesystem: ${execLines (line "btrfs-balance-data")}")
            ];
          in
          builtins.deepSeq guards (
            pkgs.runCommand "btrfs-gc-guard-target-render-check" { } ''
              echo "btrfs-gc-guard reads the store's filesystem on nix-gc and nix-build-cleanup, the root on both balance units" > $out
            ''
          );

        # Freeze-7 scrub contract: exit 1 (canceled/guard-stopped) is the
        # ONLY tolerated non-zero scrub exit; exit 3 (csum errors —
        # journal 2026-09-21 @data csum=129533) must stay a hard failure
        # as the corruption tripwire. Widening SuccessExitStatus would
        # silently defuse it (the @data repair policy's Oct-5 deadline
        # rides on this signal). Also pins the freeze-7 timer half:
        # Persistent=false (no boot catch-up stampede) + the serial
        # After= chain (root -> data -> pool, asDropin so the template's
        # ExecStart survives). Negative-proven by
        # scripts/negative-test-lints.sh (scrub group).
        scrub-exit-contract =
          let
            cfg = inputs.self.nixosConfigurations.evo-x2.config;
            scrubSvc = cfg.systemd.services."btrfs-scrub@".serviceConfig;
            dataSvc = cfg.systemd.services."btrfs-scrub@data";
            poolSvc = cfg.systemd.services."btrfs-scrub@mnt\\x2dpool";
            contractGuards =
              lib.throwIfNot (scrubSvc.SuccessExitStatus == [ 1 ])
                "scrub-exit-contract: SuccessExitStatus != [ 1 ] — exit 3 (csum corruption) must stay a hard failure"
                (
                  lib.throwIfNot (cfg.systemd.timers."btrfs-scrub@".timerConfig.Persistent == false)
                    "scrub-exit-contract: scrub timer Persistent must be false (boot catch-up stampede)"
                    (
                      lib.throwIfNot (dataSvc.after == [ "btrfs-scrub@-.service" ])
                        "scrub-exit-contract: /data scrub must serialize after root"
                        (
                          lib.throwIfNot (poolSvc.after == [ "btrfs-scrub@data.service" ])
                            "scrub-exit-contract: pool scrub must serialize after /data"
                            (
                              lib.throwIfNot (dataSvc.overrideStrategy == "asDropin" && poolSvc.overrideStrategy == "asDropin")
                                "scrub-exit-contract: instance overrides must be asDropin (a full unit file shadows the template)"
                                true
                            )
                        )
                    )
                );
          in
          builtins.deepSeq contractGuards (
            pkgs.runCommand "scrub-exit-contract-check" { } ''
              echo "scrub contract OK (exit-1-only tolerance, no catch-up, serialized)" > $out
            ''
          );

        # Socket-bridge exit contract (2026-10-07 deploy-exit-4 class):
        # Accept=true per-connection socat bridges (fastflowlm@,
        # llama-vlm-<name>@) exit 143 when systemd stop-SIGTERMs them —
        # socat propagates TERM as an exit code (code=exited, NOT a
        # signal-kill), so without SuccessExitStatus = [ 143 ] every
        # PLANNED stop (memory-guard Zone-6 sacrifice, idle TTL, unit
        # churn, shutdown) parks the instance FAILED and exit-4s any
        # deploy running at that moment (live: guard trip #2211
        # mid-switch 2026-10-07 17:06). fastflowlm enumerated; llama-vlm
        # DERIVED from its own servers attrset — the module only ever
        # generates socat bridges, so family-internal derivation cannot
        # false-positive a non-socat design (tree-wide Accept=true
        # auto-classing stays an owner decision, source report §g.2).
        # No crash-visibility tradeoff: bridges are stateless, sockets
        # re-spawn per connection, backends keep their own failure
        # metrics. Negative-proven by scripts/negative-test-lints.sh
        # (bridge group).
        bridge-exit-contract =
          let
            cfg = inputs.self.nixosConfigurations.evo-x2.config;
            vlmTemplates =
              if cfg.services.llama-vlm.enable then
                map (name: "llama-vlm-${name}@") (builtins.attrNames cfg.services.llama-vlm.servers)
              else
                [ ];
            # fastflowlm@ only exists under mkIf enable (service DISABLED on
            # evo-x2 2026-11-05) — derive it like vlmTemplates so the
            # contract tracks module state instead of eval-failing on
            # absence.
            flmTemplates = if cfg.services.fastflowlm.enable then [ "fastflowlm@" ] else [ ];
            bridgeTemplates = flmTemplates ++ vlmTemplates;
            contractGuards = builtins.all (
              tmpl:
              lib.throwIfNot (cfg.systemd.services."${tmpl}".serviceConfig.SuccessExitStatus == [ 143 ])
                "bridge-exit-contract: ${tmpl} SuccessExitStatus != [ 143 ] — planned stops would park the bridge FAILED and exit-4 concurrent deploys (2026-10-07 class)"
                true
            ) bridgeTemplates;
          in
          builtins.deepSeq contractGuards (
            pkgs.runCommand "bridge-exit-contract-check" { } ''
              echo "bridge exit contract OK (${toString (lib.length bridgeTemplates)} Accept=true socat templates tolerate exit 143)" > $out
            ''
          );

        # Boot-mirror path-trigger contract (2026-10-17 gen-922 stale-boot
        # class): the sync unit must be re-triggered by /boot/loader/entries
        # changes so ANY gen-install path (raw switch-to-configuration/stc,
        # not just deploy.sh's provisioner restart) refreshes the Samsung
        # ESP — and an unmounted mirror must stay a condition-skip, never a
        # boot failure (wants-not-requires: nofail mount +
        # ConditionPathIsMountPoint on the service). The module's own
        # assertions fire only at toplevel build; this check forces the
        # rendered values on every `nix flake check` (incl. --no-build).
        # Negative-proven by scripts/negative-test-lints.sh (bootmirror
        # group).
        boot-mirror-path-trigger =
          let
            cfg = inputs.self.nixosConfigurations.evo-x2.config;
            pathCfg = cfg.systemd.paths.boot-mirror-sync.pathConfig;
            svcCfg = cfg.systemd.services.boot-mirror-sync;
            contractGuards =
              lib.throwIfNot (pathCfg.PathChanged or null == [ "/boot/loader/entries" ])
                "boot-mirror-path-trigger: PathChanged must watch /boot/loader/entries — without it, non-deploy gen-installs leave the Samsung ESP stale (gen-922 class)"
                (
                  lib.throwIfNot (pathCfg.Unit or null == "boot-mirror-sync.service")
                    "boot-mirror-path-trigger: path unit must trigger boot-mirror-sync.service"
                    (
                      lib.throwIfNot (lib.elem "multi-user.target" cfg.systemd.paths.boot-mirror-sync.wantedBy)
                        "boot-mirror-path-trigger: path unit must be wantedBy multi-user.target so the watch arms at boot"
                        (
                          lib.throwIfNot (svcCfg.unitConfig.ConditionPathIsMountPoint or null == "/boot-mirror")
                            "boot-mirror-path-trigger: service must keep ConditionPathIsMountPoint — a path-unit trigger with an unmounted Samsung must condition-skip, never fail"
                            (
                              lib.throwIfNot (lib.elem "nofail" cfg.fileSystems."/boot-mirror".options)
                                "boot-mirror-path-trigger: mirror filesystem must stay nofail (a detached Samsung degrades, never blocks boot)"
                                true
                            )
                        )
                    )
                );
          in
          builtins.deepSeq contractGuards (
            pkgs.runCommand "boot-mirror-path-trigger-check" { } ''
              echo "boot-mirror path-trigger contract OK (PathChanged watch, boot-armed, condition-skip posture)" > $out
            ''
          );

        # Boot-mirror path-trigger RUNTIME verdict selftest (2026-11-22). The
        # eval contract above pins the unit SHAPE; it says nothing about the
        # trigger's runtime state, and the trigger was deaf for the whole boot
        # for five weeks (0 path-triggered syncs in 90 h) while every check
        # stayed green. pre-reboot-check §11 now fails on that state through
        # a pure verdict function; this selftest drives it through every
        # state pair without root or hardware, and trips if the gate stops
        # feeding live unit state to the verdict (a deleted call would go
        # phantom-green).
        pre-reboot-trigger-selftest =
          pkgs.runCommand "pre-reboot-trigger-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                gnugrep
              ];
            }
            ''
              scratch=$(mktemp -d)
              cp ${root}/scripts/pre-reboot-check.sh "$scratch/pre-reboot-check.sh"
              ${pkgs.bash}/bin/bash "$scratch/pre-reboot-check.sh" selftest
              if ! grep -q 'mirror_trigger_verdict "$MIRROR_PATH_STATE"' ${root}/scripts/pre-reboot-check.sh; then
                echo "FAIL: pre-reboot-check §11 no longer feeds live unit state to the trigger verdict"
                exit 1
              fi
              # §14 (2026-12-01): the mount-point verdict table above is only
              # worth something while the fstab loop feeds it live mount points.
              if ! grep -q 'fstab_mount_verdict "$MOUNTPOINT"' ${root}/scripts/pre-reboot-check.sh; then
                echo "FAIL: pre-reboot-check §14 no longer feeds fstab mount points to the mount-point verdict"
                exit 1
              fi
              touch $out
            '';

        # Crash-loop backoff contract (2026-11-15, review finding on the
        # 2026-11-14 RestartSteps commit): llama-rag's embeddings/reranker
        # units and nsfw-classifier gained RestartSteps=5 +
        # RestartMaxDelaySec=15min (the flm x5 SIGABRT pile-driver class)
        # with NO gate — a refactor dropping the two lines passed every
        # existing check. This pins the RENDERED serviceConfig on every
        # `nix flake check` (incl. --no-build): the throws fire at eval
        # time, so the gate cannot be skipped by a no-build run.
        # llama-reranker + nsfw-classifier are disabled on evo-x2 (reranker
        # leg off since 2026-10-02; classifier enable commented out), so
        # both force-enable through ONE extendModules throwaway — the
        # never-touches-the-tree pattern (offsite-borg-positive-render
        # above). Negative-proven by scripts/negative-test-lints.sh
        # (backoff group).
        crash-loop-backoff-contract =
          let
            evo = inputs.self.nixosConfigurations.evo-x2.config;
            forceEnabled = inputs.self.nixosConfigurations.evo-x2.extendModules {
              modules = [
                { services.llama-rag.reranker.enable = lib.mkOverride 50 true; }
                { services.nsfw-classifier.enable = lib.mkOverride 50 true; }
              ];
            };
            unitCfgs = {
              llama-embeddings = evo.systemd.services.llama-embeddings.serviceConfig;
              llama-reranker = forceEnabled.config.systemd.services.llama-reranker.serviceConfig;
              nsfw-classifier = forceEnabled.config.systemd.services.nsfw-classifier.serviceConfig;
            };
            pin =
              unit: attr: want:
              lib.throwIfNot (unitCfgs.${unit}.${attr} or null == want)
                "crash-loop-backoff-contract: ${unit} lost serviceConfig.${attr} = ${toString want} — a fixed RestartSec lets a crash-loop fire five FULL model loads in ~50s under an IO storm (the flm x5 SIGABRT pile-driver class)"
                true;
            backoffGuards =
              (pin "llama-embeddings" "RestartSteps" 5)
              && (pin "llama-embeddings" "RestartMaxDelaySec" "15min")
              && (pin "llama-reranker" "RestartSteps" 5)
              && (pin "llama-reranker" "RestartMaxDelaySec" "15min")
              && (pin "nsfw-classifier" "RestartSteps" 5)
              && (pin "nsfw-classifier" "RestartMaxDelaySec" "15min");
          in
          builtins.deepSeq backoffGuards (
            pkgs.runCommand "crash-loop-backoff-contract-check" { } ''
              echo "crash-loop backoff contract OK (RestartSteps=5 + RestartMaxDelaySec=15min on llama-embeddings, llama-reranker, nsfw-classifier)" > $out
            ''
          );

        # Start contract of the llama.cpp RAG servers (2026-12-27): a unit is
        # started only once /health answers 200 on its own port, under a
        # bounded TimeoutStartSec, so a wedged model load FAILS the unit
        # (Restart backoff, a failed unit in every probe) instead of reading
        # active with /health 503 for days (15 starts from 2026-12-22 17:49 to
        # 2026-12-27, silent: the server spun in ROCr's code-object load).
        # Same never-touches-the-tree force-enable for the reranker leg. The
        # vision backend (llama-vlm, Type=exec behind a psi gate) carries the
        # same judge on its backend port: 60 tries 10 s apart inside the
        # 10-min load budget of its 25-min TimeoutStartSec.
        # Negative-proven by scripts/negative-test-lints.sh (ragstart group).
        llama-rag-start-contract =
          let
            evo = inputs.self.nixosConfigurations.evo-x2.config;
            rag = evo.services.llama-rag;
            forceEnabled = inputs.self.nixosConfigurations.evo-x2.extendModules {
              modules = [
                { services.llama-rag.reranker.enable = lib.mkOverride 50 true; }
              ];
            };
            cfgs = {
              llama-embeddings = evo.systemd.services.llama-embeddings.serviceConfig;
              llama-reranker = forceEnabled.config.systemd.services.llama-reranker.serviceConfig;
            };
            check =
              unit: port:
              lib.throwIfNot (cfgs.${unit}.TimeoutStartSec or null == "5min")
                "llama-rag-start-contract: ${unit} lost serviceConfig.TimeoutStartSec = 5min — a wedged model load outlives the start budget and the unit reads active (2026-12-22..27)"
                (
                  lib.throwIfNot
                    (
                      lib.hasInfix "http://${rag.host}:${toString port}/health" (cfgs.${unit}.ExecStartPost or "")
                      && lib.hasInfix "--retry-all-errors" (cfgs.${unit}.ExecStartPost or "")
                    )
                    "llama-rag-start-contract: ${unit} ExecStartPost does not judge /health on its own port ${toString port} with --retry-all-errors — a 503 during the load would fail the unit at once, or nothing judges the load at all"
                    true
                );
            vlm = evo.services.llama-vlm;
            vlmCheck =
              name: s:
              lib.throwIfNot
                (evo.systemd.services."llama-vlm-${name}".serviceConfig.TimeoutStartSec or null == "25min")
                "llama-rag-start-contract: llama-vlm-${name} lost serviceConfig.TimeoutStartSec = 25min — the psi gate's 15 min and the load judge's 10 min no longer fit the start budget"
                (
                  lib.throwIfNot
                    (
                      lib.hasInfix "http://127.0.0.1:${toString s.backendPort}/health" (
                        evo.systemd.services."llama-vlm-${name}".serviceConfig.ExecStartPost or ""
                      )
                      && lib.hasInfix "--retry-all-errors" (
                        evo.systemd.services."llama-vlm-${name}".serviceConfig.ExecStartPost or ""
                      )
                    )
                    "llama-rag-start-contract: llama-vlm-${name} ExecStartPost does not judge /health on its backend port ${toString s.backendPort} with --retry-all-errors — a wedged model load would read active (running)"
                    true
                );
          in
          builtins.deepSeq
            [
              rag.host
              (check "llama-embeddings" rag.embeddingsPort)
              (check "llama-reranker" rag.rerankerPort)
              (lib.throwIfNot (vlm.servers != { })
                "llama-rag-start-contract: llama-vlm declares no server on evo-x2 — the vision leg asserts nothing"
                true
              )
              (lib.mapAttrs vlmCheck vlm.servers)
            ]
            (
              pkgs.runCommand "llama-rag-start-contract-check" { } ''
                echo "llama-rag start contract OK (TimeoutStartSec=5min + ExecStartPost judges /health on llama-embeddings, llama-reranker; the vision backend judges its backend port under 25min)" > $out
              ''
            );

        # The reranking leg serves hermes (2026-12-27). Pins the end of the
        # hermes-owned llama-server class: the leg is ON on evo-x2 (hermes's
        # Mnemosyne memory reranks through :8849), its unit is wired like
        # the embeddings one, Gatus carries the liveness, the functional
        # /v1/rerank and the rogue-servers probes, the signoz rule exists,
        # and the leak collector emits the rogue gauge (grep on the REAL
        # rendered script). While the leg was off (2026-10-02 to 2026-12-26)
        # hermes's nightly reindex spawned its own server as the hermes
        # user. Negative legs: scripts/negative-test-lints.sh, CASES=ragconsumer.
        llama-rag-reranker-consumer =
          let
            evo = inputs.self.nixosConfigurations.evo-x2.config;
            rag = evo.services.llama-rag;
            unit = evo.systemd.services.llama-reranker or null;
            checks = evo.services.integration.llama-rag.checks;
            one =
              name:
              let
                found = builtins.filter (c: c.name == name) checks;
              in
              lib.throwIfNot (builtins.length found == 1)
                "llama-rag-reranker-consumer: expected exactly one Gatus check named '${name}' under services.integration.llama-rag.checks, found ${toString (builtins.length found)}"
                (builtins.head found);
            rerank = one "llama.cpp Reranker Inference";
            rogue = one "llama.cpp Rogue Servers";
            rerankConditions = builtins.concatStringsSep " " rerank.conditions;
            rogueConditions = builtins.concatStringsSep " " rogue.conditions;
            say = cond: msg: lib.throwIfNot cond "llama-rag-reranker-consumer: ${msg}" true;
            collector = evo.systemd.services.llama-rag-leak-metrics.serviceConfig.ExecStart;
          in
          builtins.deepSeq
            [
              (say rag.reranker.enable "the reranking leg is off on evo-x2 — hermes's Mnemosyne memory reranks through :8849, and without this unit its nightly job is back to spawning its own server (platforms/nixos/system/configuration.nix, services.llama-rag.reranker.enable)")
              (say (unit != null) "no llama-reranker unit is declared while the leg is on")
              (say (builtins.elem "multi-user.target" unit.wantedBy) "llama-reranker is not wanted by multi-user.target — nothing starts it at boot")
              (say (lib.hasInfix "--reranking" unit.serviceConfig.ExecStart) "llama-reranker ExecStart lost --reranking — the unit would serve embeddings, not /v1/rerank")
              (say
                (
                  lib.hasPrefix "+" unit.serviceConfig.ExecStartPre
                  && lib.hasInfix (toString rag.rerankerPort) unit.serviceConfig.ExecStartPre
                )
                "llama-reranker lost its root port guard on its own port — a hermes-spawned holder of :8849 would keep the unit from starting"
              )
              (say (builtins.isString (one "llama.cpp Reranker").name) "the liveness check 'llama.cpp Reranker' is missing")
              (say
                (
                  rerank.method or null == "POST"
                  && lib.hasInfix "/v1/rerank" rerank.url
                  && lib.hasInfix "\"results\":" rerankConditions
                )
                "the functional rerank probe must POST /v1/rerank and require \"results\" in the body — /health is 200 on a wedged server (2026-11-25 class)"
              )
              (say (
                lib.hasInfix "llama_rag_rogue_servers 0" rogueConditions
                && lib.hasInfix "llama_rag_scrape_errors 1" rogueConditions
              ) "the rogue-servers probe must require llama_rag_rogue_servers 0 and fail closed on scrape errors")
              (say (evo.environment.etc ? "signoz/rules/llama-reranker-down.json")
                "the signoz rule llama-reranker-down.json is missing while the leg is on (_signoz-alerts.nix, rerankerRules)"
              )
            ]
            (
              pkgs.runCommand "llama-rag-reranker-consumer-check" { script = collector; } ''
                # The REAL rendered collector ($script: its store path from the
                # attr): the rogue gauge is emitted from a count taken by owner
                # uid, beside the foreign-port journal line.
                grep -qF 'echo "llama_rag_rogue_servers $rogues"' "$script" \
                  || { echo "llama-rag-reranker-consumer: the leak collector no longer emits llama_rag_rogue_servers"; exit 1; }
                grep -qF 'ROGUE llama-server' "$script" \
                  || { echo "llama-rag-reranker-consumer: the leak collector no longer journalled a rogue server"; exit 1; }
                grep -qF '!= "$module_uid"' "$script" \
                  || { echo "llama-rag-reranker-consumer: the rogue count no longer compares the owner uid with the module's"; exit 1; }
                touch $out
              ''
            );

        # Gitleaks positive-coverage selftest (2026-09-15, closes the
        # 40-hex saga): turns the retracted TODO rows 357/361 claims
        # into tested invariants. CORRECTED ATTRIBUTION (the harvested
        # claim was wrong twice — this selftest's first run caught it):
        # (1) `sq0atp-` keys the SQUARE access-token rule, NOT
        # sourcegraph-access-token; (2) sourcegraph-access-token's
        # bare-40-hex alternative fired with a rule keyword
        # (sgp_/sourcegraph) ANYWHERE in the file — that class
        # false-positived on flake.nix's ~15 `github:` rev pins
        # (2026-09-16: 17 findings blocking every hooked commit), so
        # .gitleaks.toml now OVERRIDES the rule to sgp_-prefixed
        # shapes only; the keyword-armed bare-hex positive became a
        # NEGATIVE (negative-hex-with-keyword.txt) and
        # positive-sourcegraph-local.txt covers the override's
        # sgp_local_ alternative. Fixtures live in
        # tests/fixtures/gitleaks/ with NO path allowlist — gitleaks
        # skips allowlisted paths at the WALKER level (a real token
        # pasted into an allowlisted file would be invisible), so the
        # fixtures must stay clean under the repo config on their
        # own; gitleaks entropy gates need realistic
        # literals (an all-'a' token passes the regex but dies at
        # entropy ≥2 — the original failure of this selftest).
        # Fixture tokens are TEMPLATES, never literals: @HEX40@ is
        # substituted with a deterministic sha256-derived hex at scan
        # time, because GitHub push protection pattern-matches raw
        # blobs and IGNORES .gitleaks.toml allowlists — a literal
        # sgp_ fixture blocked the 2026-09-15 master push (GH013).
        # buildcacheDirs ↔ KNOWN_CACHE_ENTRIES parity guard
        # (scripts/check-buildcache-known-parity.sh). Extracts the
        # literal dirs from buildcache.nix and the names from the das-
        # link KNOWN array and asserts full coverage — the [6] drift
        # class fails at CI instead of at the next manual re-fire
        # (2026-10-02 re-fire-9). Selftesting: the positive control
        # plus three deliberate drift shapes must FAIL (gitleaks-
        # coverage-selftest house pattern).
        buildcache-known-parity = pkgs.runCommand "buildcache-known-parity" { } ''
          ${pkgs.bash}/bin/bash ${root}/scripts/check-buildcache-known-parity.sh --selftest \
            ${root}/modules/nixos/services/buildcache.nix \
            ${root}/scripts/das-link-recovery-check.sh \
            | tee $out
        '';

        # Post-deploy probe fixture selftest (2026-11-08): the 2026-10-28
        # ingest probe + unit_enabled gate sweep shipped verification-checked-
        # only (docs/status/2026-10-28_01-20_… §b.1/b.2) — the probe's status
        # matrix (2xx pass; 401/403/405/400/422 each → their NAMED fail
        # diagnosis + transport-reset catch-all) runs against a fixture HTTP
        # server, the wants-symlink harness against a fixture /etc/systemd/
        # system reached THROUGH a symlink (the trailing-slash trap), plus
        # wiring pins so a re-inline of either function in
        # post-deploy-check.sh orphans the legs loudly.
        # Since 2026-12-04 the battery also carries the media-atlas auth gate probe matrix (Leg D) and its library.
        post-deploy-probe-selftest =
          pkgs.runCommand "post-deploy-probe-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                curl
                findutils
                gnugrep
                gnused
                python3
              ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/lib"
              cp ${root}/scripts/post-deploy-check.sh "$scratch/post-deploy-check.sh"
              cp ${root}/scripts/lib/pap-ingest-probe.sh "$scratch/lib/pap-ingest-probe.sh"
              cp ${root}/scripts/lib/media-atlas-auth-gate-probe.sh "$scratch/lib/media-atlas-auth-gate-probe.sh"
              cp ${root}/scripts/lib/unit-enabled-probe.sh "$scratch/lib/unit-enabled-probe.sh"
              cp ${root}/scripts/lib/polkit-agent.sh "$scratch/lib/polkit-agent.sh"
              cp ${root}/scripts/test-post-deploy-probe-fixtures.sh "$scratch/test-post-deploy-probe-fixtures.sh"
              # /usr/bin/env does not exist in the sandbox.
              sed -i "1s|.*|#!${pkgs.bash}/bin/bash|" "$scratch/test-post-deploy-probe-fixtures.sh"
              ${pkgs.bash}/bin/bash "$scratch/test-post-deploy-probe-fixtures.sh"
              touch $out
            '';

        # Pool-smart collector regression fixtures (2026-11-08): the
        # 2026-09-12 fixture harness lived in /tmp and died with the tmpfs.
        # The collector body is EXTRACTED from the staged module copy (the
        # same file the system builds from) — Nix indented-string escapes
        # unescaped, the three interpolations (textfileDir, threshold,
        # drive list) substituted with fixture seams — then driven with a
        # stub smartctl: healthy world, counter-mutation + FAILED-health
        # flips, bridge-swallowed attribute table (fail-closed), and the
        # absent-drive / whole-DAS contracts.
        pool-smart-collector-selftest =
          pkgs.runCommand "pool-smart-collector-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                gawk
                gnugrep
                gnused
              ];
            }
            ''
              scratch=$(mktemp -d)
              mkdir -p "$scratch/modules/nixos/services"
              cp ${root}/modules/nixos/services/pool-smart-metrics.nix "$scratch/modules/nixos/services/pool-smart-metrics.nix"
              cp ${root}/scripts/test-pool-smart-collector.sh "$scratch/test-pool-smart-collector.sh"
              # /usr/bin/env does not exist in the sandbox.
              sed -i "1s|.*|#!${pkgs.bash}/bin/bash|" "$scratch/test-pool-smart-collector.sh"
              ${pkgs.bash}/bin/bash "$scratch/test-pool-smart-collector.sh" "$scratch/modules/nixos/services/pool-smart-metrics.nix"
              touch $out
            '';

        # Google Takeout pipeline selftests (2026-11-14): the fleet tools will
        # touch ~3 TB across several accounts, and a silent regression there
        # costs a corrupted archive rather than a visible failure — so their
        # fixture batteries run on every `nix flake check` instead of by hand.
        # Every leg is hermetic (fixtures under XDG_CACHE_HOME, no pool/no
        # network). The scripts re-invoke THEMSELVES (`"$0" index …`), hence
        # the copy + shebang rewrite (/usr/bin/env is absent in the sandbox).
        # Legs (asserted below; measured, do not guess): verify 12
        # (incl. the self-derivation WARN contract, the per-account manifest
        # path, the partial/wrong-size manifest negative, --no-hash, raw-zip-
        # name tolerance, and the real-world size-form band pins),
        # dedup 21 (index/plan/
        # balance/account isolation), intake 14 (registry + page discovery +
        # account-email gate: wrong-account rejected, email-less rejected,
        # --force override, --list, --ingest chain),
        # browser-rename 7 (dry-run, promote, same-size CRC corruption, marker
        # persistence, size mismatch, leftover reporting), extract 9
        # (dry-run-no-write, capacity gate, pattern root guard, happy path,
        # member scoping, rc11 skip, corrupt zip, extra-file reconciliation,
        # listing reuse), rename-loop 8 (--once complete/incomplete, bounded
        # completion, same-size CRC corruption times out honestly + marker +
        # log evidence), status 9 (parts count, ledger stats, preflight
        # pass/fail/skip, verify stamps green+fail, missing staging +
        # missing root, latest-ledger-cycle fallback on a no-date-suffix
        # staging basename), audit-immich 23 (Gate G3.5, 2026-12-19: the
        # checksum join of the Photos product against a stubbed Immich —
        # all-agree, time differs / tolerance, GPS missing / differs, media
        # missing, description and favorite differ, archive blind is a WARN,
        # archived asset joined, Immich unreachable is no verdict, zero media
        # never passes, usage, bad source, zips source, extracted-only refusal,
        # the key travels in a 0600 header file and never in argv, paging per
        # visibility, ISO-date arithmetic against coreutils date, an
        # extension-less component is media and never borrows a sibling's
        # sidecar, an asset the archive listing repeats counts once), download 14 (render-page, 2026-12-19: the owner's
        # download-all.html — one anchor per part in page order with file name
        # and size, mode 0600, HTML escaped, a default name for a manifest row,
        # the button counts every anchor, a link count that differs from the
        # part count is refused and writes nothing, ingest-html ends with the
        # page), ingest-photos 53 (2026-12-19: a stub immich-go records its
        # argv — scope photos feeds the extracted product tree and runs the
        # extract first when it is absent, scope all feeds the declared zips,
        # the three stacking values are explicit and a Keep* value is refused
        # without an upload, `upload` is the first argument and every long flag
        # is double-dashed, dry-run prints its plan and uploads nothing, the
        # content audit runs after a clean run and a FAIL fails the wrapper,
        # key contract: missing key names the converger and the rotation, a
        # 0644 file is rejected, a 0400 file is read with its URL, the
        # environment key wins, the env-key run falls back to the manifest
        # port; zip list: a declared part that is missing dies naming it, the
        # legacy part-*.zip glob still feeds, an empty staging dies).
        takeout-selftests =
          pkgs.runCommand "takeout-selftests"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                findutils
                gawk
                gnugrep
                gnused
                jq
                unzip
                zip
              ];
            }
            ''
              scratch=$(mktemp -d)
              export HOME="$scratch"
              export XDG_CACHE_HOME="$scratch/cache"
              mkdir -p "$XDG_CACHE_HOME"
              scripts="takeout-verify takeout-dedup takeout-intake takeout-browser-rename takeout-extract takeout-rename-loop takeout-status takeout-audit-immich takeout-download takeout-ingest-photos"
              for s in $scripts; do
                cp ${root}/scripts/"$s".sh "$scratch/$s.sh"
                sed -i "1s|.*|#!${pkgs.bash}/bin/bash|" "$scratch/$s.sh"
                chmod +x "$scratch/$s.sh"
              done
              rc=0
              for s in $scripts; do
                echo "=== $s ==="
                ${pkgs.bash}/bin/bash "$scratch/$s.sh" --selftest >"$scratch/$s.log" 2>&1 || rc=1
                cat "$scratch/$s.log"
              done >selftest.log 2>&1
              cat selftest.log
              # Leg-count floor (2026-11-14): a leg silently deleted, renamed,
              # or with its marker idiom changed must fail the build instead
              # of passing vacuously. Re-measure before touching this table.
              for s in $scripts; do
                pass=$(grep -c '^PASS' "$scratch/$s.log" || true)
                legs=$(grep -c '^leg .*: OK' "$scratch/$s.log" || true)
                case "$s" in
                  takeout-verify) want_pass=12; want_legs=0 ;;
                  takeout-dedup) want_pass=0; want_legs=21 ;;
                  takeout-intake) want_pass=0; want_legs=14 ;;
                  takeout-browser-rename) want_pass=5; want_legs=2 ;;
                  takeout-extract) want_pass=9; want_legs=0 ;;
                  takeout-rename-loop) want_pass=0; want_legs=8 ;;
                  takeout-status) want_pass=0; want_legs=9 ;;
                  takeout-audit-immich) want_pass=1; want_legs=23 ;;
                  takeout-download) want_pass=1; want_legs=14 ;;
                  takeout-ingest-photos) want_pass=1; want_legs=53 ;;
                esac
                if [ "$pass" -ne "$want_pass" ] || [ "$legs" -ne "$want_legs" ]; then
                  echo "LEG-COUNT MISMATCH: $s expected $want_pass PASS + $want_legs leg-OK, got $pass + $legs"
                  rc=1
                fi
              done
              [ "$rc" -eq 0 ] || exit 1
              cp selftest.log $out
            '';

        # immich-api-key stale-mktemp sweep selftest (2026-11-19): the root
        # converger's sweep (gen-1010 debris class — a mint crash between
        # mktemp and mv leaves a root-owned 0400 orphan) is tested against
        # the SHIPPED script text, extracted from the built derivation: old
        # `.immich-api-key.*` debris dies from EVERY declared key dir, fresh
        # debris survives (in-flight mint grace), the real 0400 key file and
        # non-matching names survive.
        # immich-api-key-sweep-selftest: LINUX-ONLY (prom-tmp-janitor
        # precedent, 2026-11-16). The provision helper's script embeds
        # systemd state, and the 2026-11-20 root-nixpkgs float (0bb82723)
        # made `pkgs.systemd` unavailable on aarch64-darwin — the check
        # died "systemd-262 not available" and blocked EVERY .nix commit
        # repo-wide (the pre-commit hook walks --all-systems). On darwin
        # the attr stays present as a named no-op so the check name set
        # is stable across systems. 2026-11-21.
        immich-api-key-sweep-selftest =
          let
            provision = (import ../../../lib/default.nix lib).mkImmichApiKeyProvision {
              inherit pkgs;
              config = { };
              keys = {
                takeout-import = {
                  permissions = [ "asset.read" ];
                  keyFile = "/var/lib/immich-api-keys/takeout-import.env";
                  owner = "lars";
                  group = "users";
                  url = "http://127.0.0.1:2283";
                  restartUnits = [ ];
                };
                hub = {
                  permissions = [ "asset.view" ];
                  keyFile = "/var/lib/other-keys/hub.env";
                  owner = "lars";
                  group = "users";
                  url = null;
                  restartUnits = [ ];
                };
              };
            };
          in
          if pkgs.stdenv.hostPlatform.isLinux then
            pkgs.runCommand "immich-api-key-sweep-selftest"
              {
                nativeBuildInputs = with pkgs; [
                  bash
                  coreutils
                  findutils
                  gnugrep
                  gnused
                ];
              }
              ''
                fn=$(sed 's/^    //' ${provision}/bin/immich-api-key-provision |
                  sed -n '/^sweep_stale_tmp()/,/^}$/p')
                test -n "$fn" || { echo "FAIL: sweep_stale_tmp not extractable from the shipped script"; exit 1; }
                log() { echo "TESTLOG: $*"; }
                eval "$fn"
                d1=$PWD/keys1
                d2=$PWD/keys2
                mkdir -p "$d1" "$d2"
                printf x >"$d1/takeout-import.env" && chmod 0400 "$d1/takeout-import.env"
                printf x >"$d1/.immich-api-key.fresh"
                printf x >"$d1/.immich-api-key.stale"
                printf x >"$d1/.immich-api-keynot"
                printf x >"$d2/.immich-api-key.stale2"
                touch -d '2 days ago' "$d1/.immich-api-key.stale"
                touch -d '2 days ago' "$d1/.immich-api-keynot"
                touch -d '3 days ago' "$d2/.immich-api-key.stale2"
                sweep_stale_tmp "$d1" "$d2"
                test -f "$d1/takeout-import.env" || { echo "FAIL: real key file swept"; exit 1; }
                test -f "$d1/.immich-api-key.fresh" || { echo "FAIL: fresh debris swept (in-flight mint would break)"; exit 1; }
                test ! -e "$d1/.immich-api-key.stale" || { echo "FAIL: stale debris kept"; exit 1; }
                test -f "$d1/.immich-api-keynot" || { echo "FAIL: non-matching name swept"; exit 1; }
                test ! -e "$d2/.immich-api-key.stale2" || { echo "FAIL: second key dir not swept"; exit 1; }
                echo "PASS: sweep removes day-old mktemp debris from every key dir, keeps fresh debris + real keys"
                touch $out
              ''
          else
            pkgs.runCommand "immich-api-key-sweep-selftest-linux-only-noop" { } ''
              touch $out
            '';

        # pim-sync secret gate (2026-11-28). The dry-run timer may run with
        # PLACEHOLDER material only while this contract holds: the gate is
        # the unit's single ExecCondition, it gates all six Google/DAV
        # materials, and it keeps its three outcomes — 0 run, 1 skip (a
        # placeholder), 255 fail (a rendered sops path is missing: a render
        # defect must never read as "waiting for the owner"). The gate takes
        # its file list as arguments, so the REAL store binary runs against
        # fixtures here. The exit-3 tolerance must stay dry-run only: live,
        # a cap abort means writes were refused.
        pim-sync-secret-gate-selftest =
          let
            host = inputs.self.nixosConfigurations.evo-x2.config;
            svc = host.systemd.services.pim-sync.serviceConfig;
            condWords = lib.splitString " " (lib.head svc.ExecCondition);
            gate = lib.head condWords;
            gateArgs = lib.tail condWords;
            publisher = lib.head (lib.splitString " " (lib.head (svc.ExecStopPost or [ ])));

            # The config check takes its three paths as arguments (client
            # JSON, DAV env file, token seed directory) since 2026-12-08, so
            # the real store script runs against fixtures below.
            checkWords = lib.splitString " " (lib.elemAt svc.ExecStartPre 1);
            configCheck = lib.head checkWords;
            checkArgs = lib.tail checkWords;
            expectedCheckArgs = map toString [
              host.sops.secrets.pim_sync_oauth_client_secret.path
              host.sops.templates."pim-sync-dav-env".path
              host.services.pim-sync.tokenSeedDir
            ];

            # The expirer (2026-12-08) and the Gatus presence check that
            # reads what it leaves behind.
            expireSvc = host.systemd.services.pim-sync-metrics-expire.serviceConfig;
            expireWords = lib.splitString " " expireSvc.ExecStart;
            expirer = lib.head expireWords;
            maxAge = toString host.services.pim-sync.metricsMaxAgeSeconds;
            legMaxAgeHost = toString host.services.pim-sync.legSuccessMaxAgeSeconds;
            freshChecks = lib.filter (
              e: e.name == "pim-sync-metrics-published"
            ) host.services.gatus-config.extraEndpoints;
            expectedArgs = [
              host.sops.secrets.pim_sync_oauth_client_secret.path
              host.sops.templates."pim-sync-dav-env".path
              host.sops.secrets.pim_sync_token_personal.path
              host.sops.secrets.pim_sync_token_work.path
              host.sops.secrets.pim_sync_token_personal_calendar.path
              host.sops.secrets.pim_sync_token_work_calendar.path
            ];
            live = host.services.pim-sync.live;
            contractGuards =
              lib.throwIfNot (lib.length svc.ExecCondition == 1)
                "pim-sync-secret-gate-selftest: the secret gate must stay the unit's only ExecCondition"
                (
                  lib.throwIfNot (lib.hasSuffix "/bin/pim-sync-secret-gate" gate)
                    "pim-sync-secret-gate-selftest: ExecCondition must run pim-sync-secret-gate"
                    (
                      lib.throwIfNot (gateArgs == expectedArgs)
                        "pim-sync-secret-gate-selftest: the gate must receive all six materials (client JSON, DAV env, four tokens)"
                        (
                          lib.throwIfNot
                            (
                              lib.length svc.ExecStartPre == 2
                              && lib.hasSuffix "/bin/pim-sync-seed-tokens" (lib.elemAt svc.ExecStartPre 0)
                              && lib.hasSuffix "/bin/pim-sync-config-check" configCheck
                              && checkArgs == expectedCheckArgs
                            )
                            "pim-sync-secret-gate-selftest: ExecStartPre must be upstream's seed script, then the config check with its three paths (client JSON, DAV env file, token seed directory)"
                            (
                              lib.throwIfNot ((svc.SuccessExitStatus or [ ]) == lib.optionals (!live) [ 3 ])
                                "pim-sync-secret-gate-selftest: SuccessExitStatus must be [ 3 ] under dry-run and empty when live"
                                (
                                  # 2026-12-07: the DAV host is pinned on this host (the upstream default was the telephony vhost, 403 on every PROPFIND), and the leg metrics must reach BOTH readers: the ui unit, and node-exporter through the ExecStopPost publisher. evo-x2's contract is the ENABLED shape, because an unset metricsFile is what emptied the dashboard: these pins are unconditional and configuration.nix sets the option in the same change.
                                  let
                                    metrics = host.services.pim-sync.metricsFile;
                                    uiSvc = host.systemd.services.pim-sync-ui.serviceConfig;
                                    collectorDir = "/var/lib/prometheus-node-exporter/textfile_collectors";
                                  in
                                  lib.throwIfNot
                                    (
                                      lib.elem "PIMSYNC_DAV_URL=https://mail.artmann.tech" svc.Environment
                                      && host.services.pim-sync.davUrl == "https://mail.artmann.tech"
                                    )
                                    "pim-sync-secret-gate-selftest: PIMSYNC_DAV_URL must be pinned to https://mail.artmann.tech on evo-x2"
                                    (
                                      lib.throwIfNot (metrics != "")
                                        "pim-sync-secret-gate-selftest: evo-x2 must set services.pim-sync.metricsFile: without it the sync reports no legs and the dashboard says \"nothing observed yet\""
                                        (
                                          lib.throwIfNot
                                            (
                                              lib.elem "PIMSYNC_METRICS=${metrics}" svc.Environment
                                              && lib.elem "PIMSYNC_METRICS=${metrics}" uiSvc.Environment
                                            )
                                            "pim-sync-secret-gate-selftest: PIMSYNC_METRICS must be set on the sync unit AND the ui unit"
                                            (
                                              lib.throwIfNot
                                                (
                                                  lib.length (svc.ExecStopPost or [ ]) == 1
                                                  && lib.hasSuffix "/bin/pim-sync-metrics-publish ${metrics} ${collectorDir}" (
                                                    lib.head (svc.ExecStopPost or [ ])
                                                  )
                                                  && lib.elem "-${collectorDir}" svc.ReadWritePaths
                                                )
                                                "pim-sync-secret-gate-selftest: the metrics publisher must be the sync unit's only ExecStopPost (snapshot path, then collector dir) and the collector dir must be writable"
                                                true
                                            )
                                        )
                                    )
                                )
                            )
                        )
                    )
                )
              &&
                lib.throwIfNot
                  (
                    lib.length expireWords == 4
                    && lib.hasSuffix "/bin/pim-sync-metrics-expire" expirer
                    && lib.elemAt expireWords 1 == "/var/lib/prometheus-node-exporter/textfile_collectors"
                    && lib.elemAt expireWords 2 == maxAge
                    && lib.elemAt expireWords 3 == legMaxAgeHost
                    && expireSvc.User == "pim-sync"
                    && expireSvc.Type == "oneshot"
                    && host.systemd.timers.pim-sync-metrics-expire.timerConfig.OnUnitActiveSec == "5m"
                    && lib.length freshChecks == 1
                    &&
                      (lib.head freshChecks).conditions == [
                        "[STATUS] == 200"
                        "[BODY] == pat(*\npimsync_metrics_published_unix *)"
                      ]
                  )
                  "pim-sync-secret-gate-selftest: the expirer must run as pim-sync against the collector dir with the configured publish and leg-success max ages on a 5-minute timer, and exactly one pim-sync-metrics-published Gatus check must carry the stamp presence condition"
                  true;
          in
          builtins.deepSeq contractGuards (
            pkgs.runCommand "pim-sync-secret-gate-selftest" { nativeBuildInputs = [ pkgs.coreutils ]; } ''
              gate=${gate}
              fail() { echo "FAIL: pim-sync-secret-gate-selftest: $*" >&2; exit 1; }
              run() { local rc; "$gate" "$@" >"$fx/out" 2>&1 && rc=0 || rc=$?; echo "$rc"; }
              rc_of() { local rc; "$@" >"$fx/out" 2>&1 && rc=0 || rc=$?; echo "$rc"; }
              publisher=${publisher}
              configCheck=${configCheck}
              expirer=${expirer}
              fx=$(mktemp -d)
              for n in client dav tok1 tok2 tok3 tok4; do printf '{"ok":true}\n' > "$fx/$n"; done
              real=( "$fx/client" "$fx/dav" "$fx/tok1" "$fx/tok2" "$fx/tok3" "$fx/tok4" )

              [ "$(run "''${real[@]}")" -eq 0 ] || fail "real material must run (exit 0)"

              printf 'PLACEHOLDER\n' > "$fx/client"
              [ "$(run "''${real[@]}")" -eq 1 ] || fail "a placeholder in the first file must skip (exit 1)"
              grep -q "owner material pending ($fx/client is PLACEHOLDER)" "$fx/out" || fail "the skip must name the pending file"

              printf 'x PLACEHOLDER\n' > "$fx/tok4"
              [ "$(run "''${real[@]}")" -eq 1 ] || fail "a placeholder in the last file must skip (exit 1)"

              [ "$(run "$fx/client" "$fx/absent")" -eq 255 ] || fail "a missing file behind a placeholder must fail (exit 255), not skip"
              grep -q "sops material MISSING: $fx/absent" "$fx/out" || fail "the failure must name the missing file"

              printf '{"ok":true}\n' > "$fx/client"
              printf '{"ok":true}\n' > "$fx/tok4"
              [ "$(run "$fx/absent" "$fx/nowhere")" -eq 255 ] || fail "missing files must fail (exit 255)"
              [ "$(grep -c 'sops material MISSING' "$fx/out")" -eq 2 ] || fail "every missing file must be named"

              [ "$(run)" -eq 0 ] || fail "an empty file list is vacuously fine (exit 0)"

              # Metrics publisher: the REAL store script against fixture dirs
              # (the unit hands it the snapshot path, then the collector dir).
              pub="$fx/pub"
              mkdir -p -m 1777 "$pub/dst"
              publish() { rc_of "$publisher" "$@"; }
              : > "$pub/src"
              [ "$(publish "$pub/src" "$pub/dst")" -eq 0 ] || fail "an empty snapshot must not fail the unit (exit 0)"
              [ ! -e "$pub/dst/pim-sync.prom" ] || fail "an empty snapshot must not publish a file"
              [ "$(publish "$pub/absent" "$pub/dst")" -eq 0 ] || fail "an absent snapshot must not fail the unit (exit 0)"
              printf 'pimsync_leg_changes{leg="contacts-in",account="personal"} 0\n' > "$pub/src"
              chmod 600 "$pub/src"
              [ "$(publish "$pub/src" "$pub/nodir")" -eq 0 ] || fail "a missing collector dir must not fail the unit (exit 0)"
              grep -q "collector dir missing: $pub/nodir" "$fx/out" || fail "a missing collector dir must be named"
              [ "$(publish "$pub/src" "$pub/dst")" -eq 0 ] || fail "a written snapshot must publish (exit 0)"
              [ "$(head -n 1 "$pub/dst/pim-sync.prom")" = "$(cat "$pub/src")" ] || fail "the published file must start with the snapshot"
              grep -q '^# HELP pimsync_metrics_published_unix ' "$pub/dst/pim-sync.prom" || fail "the publish stamp must carry a HELP line"
              grep -q '^# TYPE pimsync_metrics_published_unix gauge$' "$pub/dst/pim-sync.prom" || fail "the publish stamp must be declared a gauge"
              grep -q '^pimsync_metrics_published_unix [0-9]\+$' "$pub/dst/pim-sync.prom" || fail "the published file must stamp its publish time"
              [ "$(grep -c . "$pub/dst/pim-sync.prom")" -eq 4 ] || fail "the published file must be the snapshot plus HELP, TYPE and the stamp"
              [ "$(stat -c %a "$pub/dst/pim-sync.prom")" = 644 ] || fail "the published file must be 0644 (the collector runs as nobody)"
              [ "$(ls -A "$pub/dst")" = pim-sync.prom ] || fail "no temp file may stay behind"
              printf 'pimsync_leg_changes{leg="contacts-in",account="personal"} 17\n' > "$pub/src"
              [ "$(publish "$pub/src" "$pub/dst")" -eq 0 ] || fail "a second run must publish (exit 0)"
              grep -q ' 17$' "$pub/dst/pim-sync.prom" || fail "a newer snapshot must replace the older one"
              [ "$(ls -A "$pub/dst" | grep -c .)" -eq 1 ] || fail "a second run must leave exactly one file"

              # Config check: the REAL store script against fixture files
              # (client JSON, DAV env file, token seed directory). The
              # fail-loud checklist path had never been RUN before 2026-12-08.
              cfg="$fx/cfg"
              mkdir -p "$cfg/seeds"
              check() { rc_of "$configCheck" "$@"; }
              [ "$(check "$cfg/absent-client" "$cfg/dav" "$cfg/seeds")" -eq 1 ] || fail "a missing client JSON must fail the config check (exit 1)"
              grep -q "sops material MISSING: $cfg/absent-client" "$fx/out" || fail "the config check must name the missing file"
              printf '{"installed":{"client_id":"abc"}}\n' > "$cfg/client"
              [ "$(check "$cfg/client" "$cfg/absent-dav" "$cfg/seeds")" -eq 1 ] || fail "a missing DAV env file must fail the config check (exit 1)"
              printf 'PIMSYNC_DAV_USER=PLACEHOLDER\n' > "$cfg/dav"
              [ "$(check "$cfg/client" "$cfg/dav" "$cfg/seeds")" -eq 1 ] || fail "a placeholder DAV env must fail the config check (exit 1)"
              grep -q "still PLACEHOLDER: $cfg/dav" "$fx/out" || fail "the config check must name the placeholder file"
              grep -q "Go-live checklist" "$fx/out" || fail "a placeholder must print the go-live checklist"
              printf 'PIMSYNC_DAV_USER=bot\n' > "$cfg/dav"
              [ "$(check "$cfg/client" "$cfg/dav" "$cfg/seeds")" -eq 0 ] || fail "real-shaped material with no seeds must pass (exit 0)"
              printf '{"nope":1}\n' > "$cfg/client"
              [ "$(check "$cfg/client" "$cfg/dav" "$cfg/seeds")" -eq 1 ] || fail "a client JSON without .installed.client_id must fail (exit 1)"
              grep -q "not a GCP Desktop OAuth client JSON" "$fx/out" || fail "the shape failure must name what is missing"
              printf '{"installed":{"client_id":"abc"}}\n' > "$cfg/client"
              printf '{"refresh_token":null}\n' > "$cfg/seeds/personal.json"
              [ "$(check "$cfg/client" "$cfg/dav" "$cfg/seeds")" -eq 1 ] || fail "a token seed without .refresh_token must fail (exit 1)"
              grep -q "is not a Google OAuth token JSON" "$fx/out" || fail "the token shape failure must name what is missing"
              printf '{"refresh_token":"tok"}\n' > "$cfg/seeds/personal.json"
              [ "$(check "$cfg/client" "$cfg/dav" "$cfg/seeds")" -eq 0 ] || fail "real-shaped material with a seed must pass (exit 0)"

              # Metrics expirer: the REAL store script against a fixture
              # collector dir (directory, then the publish max age, then
              # the leg-success max age in seconds; the leg arm is the
              # live outcome watch, disarmed by the argument 0).
              exp="$fx/exp"
              mkdir -p "$exp"
              LEG=1800
              expire() { rc_of "$expirer" "$@"; }
              now=$(date +%s)
              [ "$(expire "$exp" 1800 "$LEG")" -eq 0 ] || fail "no published file must be a quiet no-op (exit 0)"
              printf 'pimsync_metrics_published_unix %s\n' "$(date +%s)" > "$exp/pim-sync.prom"
              [ "$(expire "$exp" 1800 "$LEG")" -eq 0 ] || fail "a fresh stamp must be kept (exit 0)"
              [ -f "$exp/pim-sync.prom" ] || fail "a fresh stamp must keep the file"
              printf 'pimsync_metrics_published_unix %s\n' "$(( $(date +%s) - 4000 ))" > "$exp/pim-sync.prom"
              [ "$(expire "$exp" 1800 "$LEG")" -eq 0 ] || fail "an expired stamp must not fail the unit (exit 0)"
              [ ! -e "$exp/pim-sync.prom" ] || fail "an expired stamp must remove the published file"
              grep -q "published metrics expired (age .*s, max 1800s)" "$fx/out" || fail "the expiry must name the age and the max age"
              printf 'pimsync_leg_changes{leg="contacts-in"} 1\n' > "$exp/pim-sync.prom"
              [ "$(expire "$exp" 1800 "$LEG")" -eq 0 ] || fail "a file without a stamp must not fail the unit (exit 0)"
              [ ! -e "$exp/pim-sync.prom" ] || fail "a file without a stamp must be removed"
              printf 'other\n' > "$exp/other.prom"
              printf 'pimsync_metrics_published_unix %s\n' "$(date +%s)" > "$exp/pim-sync.prom"
              [ "$(expire "$exp" 1 "$LEG")" -eq 0 ] || fail "a stamp at most the max age old must be kept (exit 0)"
              [ -f "$exp/pim-sync.prom" ] || fail "a stamp at most the max age old must keep the file"
              [ -f "$exp/other.prom" ] || fail "the expirer must not touch other collector files"

              # The leg-success arm (2026-12-31): a fresh publish stamp with
              # a stale success stamp must expire the copy (the outcome
              # watch); the disarmed 0 must keep it; a never-green 0 stamp
              # must expire once armed; a malformed stamp must be skipped.
              printf 'pimsync_metrics_published_unix %s\npimsync_leg_last_success_unix{leg="contacts-in",account="personal"} %s\n' "$(date +%s)" "$now" > "$exp/pim-sync.prom"
              [ "$(expire "$exp" 1800 "$LEG")" -eq 0 ] || fail "a fresh leg stamp must be kept (exit 0)"
              [ -f "$exp/pim-sync.prom" ] || fail "a fresh leg stamp must keep the file"
              printf 'pimsync_metrics_published_unix %s\npimsync_leg_last_success_unix{leg="contacts-in",account="work"} %s\n' "$(date +%s)" "$(( now - 4000 ))" > "$exp/pim-sync.prom"
              [ "$(expire "$exp" 1800 "$LEG")" -eq 0 ] || fail "a stale leg stamp must not fail the unit (exit 0)"
              [ ! -e "$exp/pim-sync.prom" ] || fail "a stale leg stamp must remove the published file"
              grep -q "published metrics expired (leg success .*s old, max 1800s)" "$fx/out" || fail "the leg expiry must name the age and the max age"
              printf 'pimsync_metrics_published_unix %s\npimsync_leg_last_success_unix{leg="contacts-out",account="personal"} %s\npimsync_leg_last_success_unix{leg="contacts-out",account="work"} %s\n' "$(date +%s)" "$now" "$(( now - 4000 ))" > "$exp/pim-sync.prom"
              [ "$(expire "$exp" 1800 0)" -eq 0 ] || fail "the disarmed watch must not fail the unit (exit 0)"
              [ -f "$exp/pim-sync.prom" ] || fail "the disarmed watch (0) must keep the file even with a stale leg"
              printf 'pimsync_metrics_published_unix %s\npimsync_leg_last_success_unix{leg="contacts-in",account="personal"} 0\n' "$(date +%s)" > "$exp/pim-sync.prom"
              [ "$(expire "$exp" 1800 "$LEG")" -eq 0 ] || fail "a never-green 0 stamp must not fail the unit (exit 0)"
              [ ! -e "$exp/pim-sync.prom" ] || fail "a never-green 0 stamp must expire the copy once armed"
              printf 'pimsync_metrics_published_unix %s\npimsync_leg_last_success_unix{leg="x"} oops\npimsync_leg_last_success_unix{leg="y"} %s\n' "$(date +%s)" "$now" > "$exp/pim-sync.prom"
              [ "$(expire "$exp" 1800 "$LEG")" -eq 0 ] || fail "a malformed leg stamp must be skipped quietly (exit 0)"
              [ -f "$exp/pim-sync.prom" ] || fail "a malformed leg stamp must not remove the file when others are fresh"

              echo "pim-sync secret gate OK (0 run, 1 skip, 255 fail; six materials gated; exit-3 tolerance dry-run only; metrics publisher copies, stamps, publishes 0644; config check fails loud on missing, placeholder and wrong-shaped material; expirer removes a stale or unstamped copy and, armed, one whose legs stopped going green)"
              touch $out
            ''
          );

        # pim-sync consent launcher selftest (2026-12-08): the real
        # scripts/pim-sync-consent.sh runs inside the build sandbox against
        # stubbed sops, sudo, curl, pim-sync, systemd-run and systemctl, with
        # every path guarded against production ones. Three mutation legs
        # run the same scenario against a broken COPY of the launcher, so a
        # leg passes only when the breakage is detected. The verdict is read
        # from the log, never from the exit code alone: one SKIP, FAIL or
        # GUARD line fails the build, and the leg count may grow but never
        # shrink below the 19 of 2026-12-08.
        pim-sync-consent-launcher-selftest =
          let
            # The test derives the repository root from its own path and
            # expects the launcher next to it under scripts/.
            scripts = pkgs.runCommand "pim-sync-consent-scripts" { } ''
              mkdir -p "$out/scripts"
              ln -s ${root + "/scripts/pim-sync-consent.sh"} "$out/scripts/pim-sync-consent.sh"
              ln -s ${root + "/scripts/test-pim-sync-consent.sh"} "$out/scripts/test-pim-sync-consent.sh"
            '';
          in
          pkgs.runCommand "pim-sync-consent-launcher-selftest"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                diffutils
                findutils
                gawk
                gnugrep
                gnused
                jq
                trash-cli
              ];
            }
            ''
              fail() { echo "FAIL: pim-sync-consent-launcher-selftest: $*" >&2; exit 1; }
              scratch=$(mktemp -d)
              export HOME="$scratch/home"
              mkdir -p "$HOME"
              log="$scratch/test.log"
              rc=0
              bash "${scripts}/scripts/test-pim-sync-consent.sh" >"$log" 2>&1 || rc=$?
              echo "--- consent test log (exit $rc) ---"
              cat "$log"
              echo "--- end of consent test log ---"
              [ "$rc" -eq 0 ] || fail "the test must exit 0 (got $rc)"
              grep -qE '^OK: [0-9]+ legs$' "$log" || fail "the test must end with its OK line"
              ! grep -qE '^(FAIL|SKIP|GUARD)' "$log" || fail "no check may FAIL, SKIP or hit the production-path GUARD"
              legs=$(sed -n 's/^OK: \([0-9][0-9]*\) legs$/\1/p' "$log")
              [ -n "$legs" ] && [ "$legs" -ge 19 ] || fail "at least the 19 legs of 2026-12-08 must run (got '$legs')"
              passed=$(grep -cE '^PASS leg [0-9]+: ' "$log" || true)
              [ "$passed" -eq "$legs" ] || fail "the OK count ($legs) must equal the PASS leg lines ($passed)"
              echo "pim-sync consent launcher OK ($legs legs; stubbed sops, sudo, curl, pim-sync and systemd-run; three mutation legs)"
              touch $out
            '';
        # helium-open fixture selftest (2026-12-05): the delegating client
        # runs against a fake browser, a fake systemctl and a fake
        # SingletonLock owner. Pins the fix for the false-wedge restarts
        # (a slow but healthy acknowledgement must not restart the
        # browser), shows the pre-fix ceiling taking the restart path, and
        # covers the start, give-up and unreachable paths.
        helium-open-selftest =
          let
            fakeHelium = pkgs.writeShellScriptBin "helium" ''
              echo "delegate $*" >>"$FAKE_LOG"
              if [ -e "$FAKE_REPLACED" ] && [ -z "''${FAKE_STAY_WEDGED:-}" ]; then
                exit 0
              fi
              echo "launcher output line" >&2
              exec sleep "$FAKE_DELAY"
            '';
            fakeSystemd =
              createOwner:
              pkgs.writeShellScriptBin "systemctl" ''
                echo "systemctl $*" >>"$FAKE_LOG"
                if [ "$2" = restart ]; then
                  : >"$FAKE_REPLACED"
                elif [ "$2" = start ] && [ "${if createOwner then "1" else "0"}" = 1 ]; then
                  ln -s "$(uname -n)-$FAKE_OWNER_PID" "$HELIUM_PROFILE_DIR/SingletonLock"
                fi
              '';
            heliumOpen =
              args: pkgs.callPackage (root + "/pkgs/helium-open.nix") ({ systemd = fakeSystemd true; } // args);
          in
          pkgs.runCommand "helium-open-selftest"
            {
              nativeBuildInputs = [
                pkgs.bash
                pkgs.perl
              ];
            }
            ''
              export PATH="${fakeHelium}/bin:$PATH"
              fx=$(mktemp -d)
              export FAKE_LOG="$fx/log" FAKE_REPLACED="$fx/replaced" HELIUM_PROFILE_DIR="$fx/profile"
              mkdir -p "$HELIUM_PROFILE_DIR"
              fail() { echo "FAIL: helium-open-selftest: $*" >&2; exit 1; }
              run() { local rc=0; "$@" >"$fx/out" 2>&1 || rc=$?; echo "$rc"; }
              expect() {
                local want="$1" message="$2" got
                shift 2
                got=$(run "$@")
                if [ "$got" != "$want" ]; then
                  echo "exit $got, wanted $want. Output and fake log:" >&2
                  cat "$fx/out" "$FAKE_LOG" >&2
                  fail "$message"
                fi
              }
              bash -c 'exec -a "helium --ozone-platform-hint=auto" perl -e "sleep 600"' &
              owner=$!
              export FAKE_OWNER_PID=$owner
              trap 'kill $owner 2>/dev/null || true' EXIT
              lock="$HELIUM_PROFILE_DIR/SingletonLock"
              export FAKE_DELAY=6
              ln -sf "$(uname -n)-$owner" "$lock"

              : >"$FAKE_LOG"
              expect 0 "a 6 s acknowledgement must succeed" "${heliumOpen { }}/bin/helium-open" "$fx/report.html"
              [ "$(grep -c '^delegate ' "$FAKE_LOG")" -eq 1 ] || fail "a healthy delegation must launch exactly once"
              grep -q systemctl "$FAKE_LOG" && fail "a healthy delegation must not touch helium.service" || true
              grep -q "launcher output line" "$fx/out" && fail "launcher output must not reach the caller on success" || true

              : >"$FAKE_LOG"
              expect 0 "the 5 s ceiling run must still converge" "${
                heliumOpen { delegateCeilingSeconds = 5; }
              }/bin/helium-open" "$fx/report.html"
              grep -q -- '--user restart helium.service' "$FAKE_LOG" || fail "the 5 s ceiling must take the restart path on a 6 s acknowledgement"

              export FAKE_DELAY=0
              rm -f "$lock" "$FAKE_REPLACED"
              : >"$FAKE_LOG"
              expect 0 "no owner: service start then delegation must succeed" "${heliumOpen { }}/bin/helium-open" "$fx/report.html"
              grep -q -- '--user start helium.service' "$FAKE_LOG" || fail "no owner must start helium.service"
              [ -L "$lock" ] || fail "the service start must produce a singleton owner"

              rm -f "$lock"
              : >"$FAKE_LOG"
              expect 1 "no owner and no start must give up with exit 1" "${
                heliumOpen {
                  startWaitSeconds = 1;
                  systemd = fakeSystemd false;
                }
              }/bin/helium-open" "$fx/report.html"
              grep -q '^delegate ' "$FAKE_LOG" && fail "no owner must never launch a browser from the caller's scope" || true
              grep -q "started no browser within 1s" "$fx/out" || fail "the give-up must say what it waited for"

              ln -sf "$(uname -n)-$owner" "$lock"
              export FAKE_DELAY=30
              : >"$FAKE_LOG"
              expect 0 "a wedged owner must be replaced and the url delivered" "${
                heliumOpen { delegateCeilingSeconds = 2; }
              }/bin/helium-open" "$fx/report.html"
              grep -q -- '--user restart helium.service' "$FAKE_LOG" || fail "a wedged owner must restart helium.service"
              [ "$(grep -c '^delegate ' "$FAKE_LOG")" -eq 2 ] || fail "the replacement must delegate exactly once more"
              grep -q "did not acknowledge within 2s" "$fx/out" || fail "the replacement must be reported"

              rm -f "$FAKE_REPLACED"
              export FAKE_STAY_WEDGED=1
              : >"$FAKE_LOG"
              expect 1 "still unreachable must give up with exit 1" "${
                heliumOpen {
                  delegateCeilingSeconds = 2;
                  replaceWaitSeconds = 1;
                }
              }/bin/helium-open" "$fx/report.html"
              grep -q "unreachable even after helium.service restart" "$fx/out" || fail "the final give-up must name the journal command"

              echo "helium-open selftest OK"
              touch $out
            '';

      };
    };
}
