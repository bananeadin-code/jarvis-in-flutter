package com.bananeadincode.jarvis_in_flutter;

interface IShellService {
    void destroy() = 16777114;

    int setWifi(boolean enabled) = 1;

    int setMobileData(boolean enabled) = 2;

    int setBluetooth(boolean enabled) = 3;

    int setBrightness(int level) = 4;

    int setAutoBrightness(boolean enabled) = 5;

    int lockScreen() = 6;

    int setAirplaneMode(boolean enabled) = 7;

    int setLocation(boolean enabled) = 8;

    int setBatterySaver(boolean enabled) = 9;

    int setDarkMode(boolean enabled) = 10;

    String bluetoothDevices() = 11;

    int setBluetoothConnection(String address, boolean connect) = 12;
}
