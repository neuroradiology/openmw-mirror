#include <gtest/gtest.h>

#include <filesystem>
#include <fstream>
#include <string>

#include "apps/openmw/mwinput/actions.hpp"
#include "apps/openmw/mwinput/bindingsmanager.hpp"

namespace MWInput
{
    namespace
    {
        struct TempFile
        {
            std::filesystem::path path;
            ~TempFile() { std::filesystem::remove(path); }
        };

        TempFile writeTempXml(const std::string& name, const std::string& body)
        {
            TempFile f{ std::filesystem::temp_directory_path() / name };
            std::ofstream out(f.path);
            out << "<?xml version=\"1.0\" encoding=\"utf-8\" ?>\n<Controller>\n" << body << "</Controller>\n";
            return f;
        }

        // Control with only a keyboard binding — no joystick binding.
        std::string keyOnlyControl(int id, int scancode)
        {
            return "<Control name=\"" + std::to_string(id) + "\" "
                   "autoChangeDirectionOnLimitsAfterStop=\"false\" "
                   "autoReverseToInitialValue=\"true\" "
                   "initialValue=\"0\" stepSize=\"MAX\" stepsPerSeconds=\"MAX\">\n"
                   "  <KeyBinder key=\"" + std::to_string(scancode) + "\" direction=\"INCREASE\" />\n"
                   "  <Channel number=\"" + std::to_string(id) + "\" direction=\"DIRECT\" percentage=\"1\" />\n"
                   "</Control>\n";
        }

        // Control with both a keyboard binding and a joystick button binding.
        std::string keyAndButtonControl(int id, int scancode, int button)
        {
            return "<Control name=\"" + std::to_string(id) + "\" "
                   "autoChangeDirectionOnLimitsAfterStop=\"false\" "
                   "autoReverseToInitialValue=\"true\" "
                   "initialValue=\"0\" stepSize=\"MAX\" stepsPerSeconds=\"MAX\">\n"
                   "  <KeyBinder key=\"" + std::to_string(scancode) + "\" direction=\"INCREASE\" />\n"
                   "  <JoystickButtonBinder button=\"" + std::to_string(button)
                + "\" direction=\"INCREASE\" deviceId=\"1\" />\n"
                   "  <Channel number=\"" + std::to_string(id) + "\" direction=\"DIRECT\" percentage=\"1\" />\n"
                   "</Control>\n";
        }

        // No file: all controller defaults should be applied from scratch.
        TEST(MWInputBindingsManagerTest, noFileAppliesControllerDefaults)
        {
            BindingsManager mgr(std::filesystem::temp_directory_path() / "empty.xml", false);
            EXPECT_EQ(mgr.getActionControllerBindingName(A_ToggleWeapon), "X Button");
            EXPECT_EQ(mgr.getActionControllerBindingName(A_ToggleSpell), "Y Button");
        }

        // File with keyboard bindings only and no joystick bindings anywhere.
        // fileHasAnyControllerBinding is false, so this is treated as a first-time
        // controller setup and defaults must be applied.
        TEST(MWInputBindingsManagerTest, keyboardOnlyFileGetsControllerDefaults)
        {
            // SDL_SCANCODE_F = 9, SDL_SCANCODE_G = 10
            auto tmp = writeTempXml(
                "test_keyboard_only.xml", keyOnlyControl(A_ToggleWeapon, 9) + keyOnlyControl(A_ToggleSpell, 10));

            BindingsManager mgr(tmp.path, true);
            EXPECT_EQ(mgr.getActionControllerBindingName(A_ToggleWeapon), "X Button");
            EXPECT_EQ(mgr.getActionControllerBindingName(A_ToggleSpell), "Y Button");
        }

        // File has at least one joystick binding (proving the user has a controller setup),
        // but A_ToggleWeapon has no joystick binding — intentionally unbound.
        // The X button default must not be re-applied on startup.
        TEST(MWInputBindingsManagerTest, intentionallyUnboundControllerBindingPreserved)
        {
            // A_Activate (9): Spacebar (SDL_SCANCODE_SPACE = 44) + Button A (SDL_CONTROLLER_BUTTON_A = 0)
            // A_ToggleWeapon (28): key F only, no joystick — the intentionally-unbound case
            auto tmp = writeTempXml("test_intentional_unbind.xml",
                keyAndButtonControl(A_Activate, 44, 0) + keyOnlyControl(A_ToggleWeapon, 9));

            BindingsManager mgr(tmp.path, true);
            EXPECT_EQ(mgr.getActionControllerBindingName(A_ToggleWeapon), "#{Interface:None}");
        }
    }
}
