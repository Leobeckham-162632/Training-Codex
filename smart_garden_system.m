function smart_garden_system()
% SMART_GARDEN_SYSTEM  MATLAB-based smart horticulture system demo.
% Run: smart_garden_system
%
% This demo simulates sensors, controls actuators, displays a dashboard,
% logs data, and provides simple prediction/alert logic.

cfg = defaultConfig();
state = defaultState(cfg);

ui = buildDashboard(cfg, state);

updateTimer = timer(...
    'ExecutionMode', 'fixedSpacing', ...
    'Period', cfg.samplePeriodSeconds, ...
    'TimerFcn', @(~,~) updateLoop());

start(updateTimer);

    function updateLoop()
        state = readSensors(state, cfg);
        state = runControlLogic(state, cfg);
        state = checkAlerts(state, cfg);
        state = updateDataLog(state, cfg);
        state = updatePrediction(state, cfg);
        updateUI(ui, state, cfg);
    end

    function cleanup()
        try
            stop(updateTimer);
            delete(updateTimer);
        catch
        end
        if isvalid(ui.fig)
            delete(ui.fig);
        end
    end

ui.fig.CloseRequestFcn = @(~,~) cleanup();
end

function cfg = defaultConfig()
% Configuration parameters.

cfg.samplePeriodSeconds = 5;

% Sensor thresholds
cfg.soilMoistureLow = 30;   % percent
cfg.soilMoistureHigh = 60;  % percent
cfg.tempHigh = 30;          % Celsius
cfg.tempLow = 8;            % Celsius
cfg.humidityLow = 40;       % percent
cfg.lightLow = 15000;       % Lux
cfg.co2Low = 350;           % ppm
cfg.ecLow = 1.2;            % mS/cm
cfg.phLow = 5.5;
cfg.phHigh = 7.5;

% Actuator settings
cfg.irrigationMinutes = 5;
cfg.ventilationMinutes = 10;
cfg.growLightMinutes = 120;

% Schedule
cfg.lightScheduleHour = 8;

% Data retention
cfg.maxLogEntries = 600;

% Prediction horizon (minutes)
cfg.predictionHorizon = 60;

% Disease detection settings
cfg.diseaseImagePath = 'plant_sample.jpg';
end

function state = defaultState(cfg)
state.timestamp = datetime('now');
state.sensors = struct(...
    'soilMoisture', 45, ...
    'soilEC', 1.5, ...
    'soilPH', 6.5, ...
    'airTemp', 24, ...
    'airHumidity', 55, ...
    'lightLux', 20000, ...
    'co2ppm', 420);

state.actuators = struct(...
    'pump', false, ...
    'valveZoneA', false, ...
    'valveZoneB', false, ...
    'fan', false, ...
    'heater', false, ...
    'growLight', false);

state.manualOverride = struct(...
    'pump', false, ...
    'growLight', false);

state.log = table(datetime.empty, [], [], [], [], [], [], [], [], [], [], ...
    'VariableNames', { ...
    'Timestamp', 'SoilMoisture', 'SoilEC', 'SoilPH', 'AirTemp', ...
    'AirHumidity', 'LightLux', 'CO2ppm', 'Pump', 'Fan', 'GrowLight'});

state.prediction = struct('soilMoistureForecast', NaN);
state.lastAlert = '';
state.lastDiseaseCheck = '';
state.nextLightOn = nextOccurrence(cfg.lightScheduleHour);
state.lightOffTime = state.nextLightOn + minutes(cfg.growLightMinutes);
end

function ui = buildDashboard(cfg, state)
ui.fig = uifigure('Name', 'Smart Garden Dashboard', 'Position', [100 100 1100 600]);

ui.sensorPanel = uipanel(ui.fig, 'Title', '实时传感器数据', 'Position', [20 300 400 280]);
ui.actuatorPanel = uipanel(ui.fig, 'Title', '设备控制', 'Position', [20 20 400 260]);
ui.plotPanel = uipanel(ui.fig, 'Title', '土壤湿度历史', 'Position', [450 20 620 560]);

ui.sensorLabels = struct();
labels = {'土壤湿度', '土壤EC', '土壤pH', '空气温度', '空气湿度', '光照Lux', 'CO2 ppm'};
fields = {'soilMoisture', 'soilEC', 'soilPH', 'airTemp', 'airHumidity', 'lightLux', 'co2ppm'};

for i = 1:numel(labels)
    y = 240 - (i-1) * 32;
    uilabel(ui.sensorPanel, 'Text', labels{i}, 'Position', [10 y 100 22]);
    ui.sensorLabels.(fields{i}) = uilabel(ui.sensorPanel, 'Text', '-', 'Position', [120 y 200 22]);
end

ui.actuatorLabels = struct();
actuators = {'pump', 'fan', 'heater', 'growLight'};
actuatorNames = {'水泵', '风扇', '加热', '补光灯'};

for i = 1:numel(actuators)
    y = 180 - (i-1) * 40;
    uilabel(ui.actuatorPanel, 'Text', actuatorNames{i}, 'Position', [10 y 80 22]);
    ui.actuatorLabels.(actuators{i}) = uilabel(ui.actuatorPanel, 'Text', 'OFF', 'Position', [100 y 60 22]);
end

ui.overridePump = uiswitch(ui.actuatorPanel, 'toggle', ...
    'Items', {'自动', '手动开'}, 'Position', [180 180 80 40]);
ui.overrideLight = uiswitch(ui.actuatorPanel, 'toggle', ...
    'Items', {'自动', '手动开'}, 'Position', [180 60 80 40]);

ui.alertLabel = uilabel(ui.actuatorPanel, 'Text', '警报: 无', 'Position', [10 10 360 22], 'FontColor', [0.8 0 0]);

ui.axes = uiaxes(ui.plotPanel, 'Position', [30 60 560 460]);
ui.axes.YLim = [0 100];
ui.axes.XLabel.String = '时间';
ui.axes.YLabel.String = '土壤湿度 (%)';
ui.axes.Title.String = '过去一小时变化';

ui.forecastLabel = uilabel(ui.plotPanel, 'Text', '预测: --', 'Position', [30 20 300 22]);

updateUI(ui, state, cfg);
end

function state = readSensors(state, cfg)
% Simulate sensor readings.
state.timestamp = datetime('now');

noise = @(s) s + randn * 0.5;
state.sensors.soilMoisture = min(max(noise(state.sensors.soilMoisture + (rand-0.5)*2), 5), 90);
state.sensors.soilEC = min(max(noise(state.sensors.soilEC + (rand-0.5)*0.1), 0.5), 3);
state.sensors.soilPH = min(max(noise(state.sensors.soilPH + (rand-0.5)*0.05), 4.5), 8);
state.sensors.airTemp = min(max(noise(state.sensors.airTemp + (rand-0.5)*0.5), 5), 38);
state.sensors.airHumidity = min(max(noise(state.sensors.airHumidity + (rand-0.5)*1.5), 20), 90);
state.sensors.lightLux = min(max(noise(state.sensors.lightLux + (rand-0.5)*1000), 2000), 60000);
state.sensors.co2ppm = min(max(noise(state.sensors.co2ppm + (rand-0.5)*20), 300), 900);

% Update manual override based on UI state.
if isfield(state, 'ui') && isvalid(state.ui.fig)
    state.manualOverride.pump = strcmp(state.ui.overridePump.Value, '手动开');
    state.manualOverride.growLight = strcmp(state.ui.overrideLight.Value, '手动开');
end

% Update next schedule if needed.
if state.timestamp >= state.lightOffTime
    state.nextLightOn = nextOccurrence(cfg.lightScheduleHour);
    state.lightOffTime = state.nextLightOn + minutes(cfg.growLightMinutes);
end
end

function state = runControlLogic(state, cfg)
% Basic IF logic.
soilLow = state.sensors.soilMoisture < cfg.soilMoistureLow;
soilHigh = state.sensors.soilMoisture > cfg.soilMoistureHigh;

if state.manualOverride.pump
    state.actuators.pump = true;
else
    if soilLow
        state.actuators.pump = true;
    elseif soilHigh
        state.actuators.pump = false;
    end
end

% Valve zones based on EC (just demo logic)
state.actuators.valveZoneA = state.actuators.pump;
state.actuators.valveZoneB = state.actuators.pump && state.sensors.soilEC < cfg.ecLow;

% Temperature control
state.actuators.fan = state.sensors.airTemp > cfg.tempHigh;
state.actuators.heater = state.sensors.airTemp < cfg.tempLow;

% Grow light control (schedule + low light)
if state.manualOverride.growLight
    state.actuators.growLight = true;
else
    scheduled = state.timestamp >= state.nextLightOn && state.timestamp <= state.lightOffTime;
    state.actuators.growLight = scheduled || state.sensors.lightLux < cfg.lightLow;
end
end

function state = checkAlerts(state, cfg)
alerts = strings(0,1);

if state.sensors.soilMoisture < cfg.soilMoistureLow
    alerts(end+1) = "土壤缺水";
end
if state.sensors.airHumidity < cfg.humidityLow
    alerts(end+1) = "空气过干";
end
if state.sensors.co2ppm < cfg.co2Low
    alerts(end+1) = "CO2偏低";
end
if state.sensors.soilPH < cfg.phLow || state.sensors.soilPH > cfg.phHigh
    alerts(end+1) = "土壤pH异常";
end

state.lastAlert = strjoin(alerts, ' | ');
if strlength(state.lastAlert) == 0
    state.lastAlert = '无';
end

% Disease detection (optional image)
state.lastDiseaseCheck = diseaseDetection(cfg.diseaseImagePath);
end

function state = updateDataLog(state, cfg)
newRow = {state.timestamp, state.sensors.soilMoisture, state.sensors.soilEC, ...
    state.sensors.soilPH, state.sensors.airTemp, state.sensors.airHumidity, ...
    state.sensors.lightLux, state.sensors.co2ppm, state.actuators.pump, ...
    state.actuators.fan, state.actuators.growLight};
state.log = [state.log; newRow];

if height(state.log) > cfg.maxLogEntries
    state.log = state.log(end-cfg.maxLogEntries+1:end, :);
end
end

function state = updatePrediction(state, cfg)
% Simple linear forecast for soil moisture.
if height(state.log) >= 5
    t = minutes(state.log.Timestamp - state.log.Timestamp(1));
    y = state.log.SoilMoisture;
    p = polyfit(t, y, 1);
    futureT = t(end) + cfg.predictionHorizon;
    state.prediction.soilMoistureForecast = polyval(p, futureT);
else
    state.prediction.soilMoistureForecast = NaN;
end
end

function updateUI(ui, state, cfg)
state.ui = ui;

ui.sensorLabels.soilMoisture.Text = sprintf('%.1f %%', state.sensors.soilMoisture);
ui.sensorLabels.soilEC.Text = sprintf('%.2f mS/cm', state.sensors.soilEC);
ui.sensorLabels.soilPH.Text = sprintf('%.2f', state.sensors.soilPH);
ui.sensorLabels.airTemp.Text = sprintf('%.1f °C', state.sensors.airTemp);
ui.sensorLabels.airHumidity.Text = sprintf('%.1f %%', state.sensors.airHumidity);
ui.sensorLabels.lightLux.Text = sprintf('%.0f Lux', state.sensors.lightLux);
ui.sensorLabels.co2ppm.Text = sprintf('%.0f ppm', state.sensors.co2ppm);

ui.actuatorLabels.pump.Text = onOff(state.actuators.pump);
ui.actuatorLabels.fan.Text = onOff(state.actuators.fan);
ui.actuatorLabels.heater.Text = onOff(state.actuators.heater);
ui.actuatorLabels.growLight.Text = onOff(state.actuators.growLight);

ui.alertLabel.Text = "警报: " + state.lastAlert;

% Update plot
if height(state.log) >= 2
    cutoff = datetime('now') - minutes(60);
    recent = state.log(state.log.Timestamp >= cutoff, :);
    plot(ui.axes, recent.Timestamp, recent.SoilMoisture, '-o', 'LineWidth', 1.5);
    ui.axes.YLim = [0 100];
    ui.axes.XLim = [cutoff datetime('now')];
    grid(ui.axes, 'on');
end

if ~isnan(state.prediction.soilMoistureForecast)
    ui.forecastLabel.Text = sprintf('预测: %d 分钟后土壤湿度约 %.1f%%', cfg.predictionHorizon, state.prediction.soilMoistureForecast);
else
    ui.forecastLabel.Text = '预测: 数据不足';
end

if strlength(state.lastDiseaseCheck) > 0
    ui.fig.Name = "Smart Garden Dashboard - " + state.lastDiseaseCheck;
end

drawnow limitrate;
end

function label = onOff(value)
if value
    label = 'ON';
else
    label = 'OFF';
end
end

function nextTime = nextOccurrence(hour)
nowTime = datetime('now');
nextTime = dateshift(nowTime, 'start', 'day') + hours(hour);
if nextTime <= nowTime
    nextTime = nextTime + days(1);
end
end

function result = diseaseDetection(imagePath)
% Basic image-based heuristic: checks green dominance.
% Returns status text.
if ~isfile(imagePath)
    result = '未检测(缺少图像)';
    return;
end

img = imread(imagePath);
if size(img,3) == 3
    greenRatio = mean(img(:,:,2), 'all') / max(mean(img, 'all'), 1);
else
    greenRatio = mean(img, 'all') / 255;
end

if greenRatio < 0.32
    result = '疑似黄化/病害';
else
    result = '叶色正常';
end
end
