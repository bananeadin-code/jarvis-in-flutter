package com.bananeadincode.jarvis_in_flutter;

interface IShellService {
    void destroy() = 16777114;

    int setWifi(boolean enabled) = 1;

    int setMobileData(boolean enabled) = 2;

    int setBluetooth(boolean enabled) = 3;
}