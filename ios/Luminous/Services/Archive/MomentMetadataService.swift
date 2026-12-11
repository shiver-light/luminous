import AVFoundation
import CoreLocation
import Foundation

@MainActor
final class MomentMetadataService {
    private let orientationService = CameraOrientationService()
    let locationService = MomentLocationService()

    func startSamplingIfNeeded() {
        let defaults = UserDefaults.standard
        if MomentArchiveSettings.recordDirection(defaults) || MomentArchiveSettings.recordPerspective(defaults) {
            orientationService.start()
        }
        if MomentArchiveSettings.recordLight(defaults)
            || MomentArchiveSettings.recordWeather(defaults)
            || MomentArchiveSettings.recordCity(defaults)
            || MomentArchiveSettings.saveExactLocation(defaults) {
            locationService.startIfAuthorized()
        }
    }

    func stopSampling() {
        orientationService.stop()
        locationService.stop()
    }

    func captureSnapshot(
        capturedAt: Date,
        cameraPosition: AVCaptureDevice.Position,
        photoData: Data,
        filmName: String?,
        archiveNumber: Int,
        defaults: UserDefaults = .standard
    ) -> (metadata: MomentMetadata, temporaryLocation: CLLocation?) {
        let recordDirection = MomentArchiveSettings.recordDirection(defaults)
        let recordPerspective = MomentArchiveSettings.recordPerspective(defaults)
        let recordLunar = MomentArchiveSettings.recordLunar(defaults)
        let recordLight = MomentArchiveSettings.recordLight(defaults)
        let recordWeather = MomentArchiveSettings.recordWeather(defaults)
        let recordCity = MomentArchiveSettings.recordCity(defaults)
        let saveExact = MomentArchiveSettings.saveExactLocation(defaults)

        var orientation: CameraOrientationMetadata?
        if recordDirection || recordPerspective {
            if var sampled = orientationService.snapshot(cameraPosition: cameraPosition, now: capturedAt) {
                if !recordDirection {
                    sampled.azimuthDegrees = nil
                    sampled.referenceFrame = .unavailable
                }
                orientation = sampled
            }
        }

        let tempLocation = locationService.latestLocation
        let validLocation: CLLocation? = (tempLocation != nil && (tempLocation?.horizontalAccuracy ?? 9999) >= 0) ? tempLocation : nil

        var locationMeta: LocationMetadata?
        if let loc = validLocation, saveExact {
            locationMeta = LocationMetadata(
                city: nil,
                latitude: loc.coordinate.latitude,
                longitude: loc.coordinate.longitude,
                altitudeMeters: loc.verticalAccuracy >= 0 ? loc.altitude : nil,
                horizontalAccuracy: loc.horizontalAccuracy,
                verticalAccuracy: loc.verticalAccuracy >= 0 ? loc.verticalAccuracy : nil,
                sampledAt: loc.timestamp,
                isCalculatedOnly: false
            )
        } else if validLocation != nil && recordCity {
            locationMeta = LocationMetadata(city: nil, sampledAt: validLocation?.timestamp)
        }

        let solar: SolarMetadata?
        if recordLight, let loc = validLocation {
            solar = SolarPositionCalculator.calculate(
                date: capturedAt,
                latitude: loc.coordinate.latitude,
                longitude: loc.coordinate.longitude
            )
        } else {
            solar = nil
        }

        let lunar: LunarMetadata? = recordLunar ? LunarPhaseCalculator.calculate(date: capturedAt) : nil
        let exif = EXIFExtractor.extract(from: photoData)
        let weather: WeatherMetadata? = (recordWeather && validLocation != nil) ? WeatherMetadata(status: .pending) : nil

        let meta = MomentMetadata(
            schemaVersion: 1,
            archiveNumber: archiveNumber,
            capturedAt: capturedAt,
            captureTimeSource: .shutterClaim,
            timeZoneIdentifier: TimeZone.current.identifier,
            location: locationMeta,
            cameraOrientation: orientation,
            weather: weather,
            solarPosition: solar,
            lunarPhase: lunar,
            cameraEXIF: exif,
            filmMetadata: FilmArchiveMetadata(
                capturedFilmName: filmName,
                currentFilmName: filmName
            )
        )

        return (meta, validLocation)
    }

    func enrichAsynchronously(
        artwork: Artwork,
        initialMetadata: MomentMetadata,
        location: CLLocation,
        artworks: ArtworkRepository,
        defaults: UserDefaults = .standard
    ) {
        let recordWeather = MomentArchiveSettings.recordWeather(defaults)
        let recordCity = MomentArchiveSettings.recordCity(defaults)
        guard recordWeather || recordCity else { return }

        Task { @MainActor in
            var updated = initialMetadata
            var changed = false

            if recordCity {
                if let city = await locationService.reverseGeocodeCity(for: location) {
                    var locMeta = updated.location ?? LocationMetadata(sampledAt: location.timestamp)
                    locMeta.city = city
                    updated.location = locMeta
                    changed = true
                }
            }

            if recordWeather {
                let weather = await WeatherMetadataService.fetchWeather(for: location)
                updated.weather = weather
                changed = true
            }

            if changed, let encoded = try? JSONEncoder().encode(updated) {
                try? artworks.updateMomentData(artwork, data: encoded)
            }
        }
    }
}
