if nixCats("core") then
  require("oil").setup({
    view_options = {
      show_hidden = true,
    },
  })

  vim.keymap.set("n", "-", function()
    require("oil").open()
  end, { desc = "Open oil buffer" })

  require("lze").load({
    {
      "telescope.nvim",
      for_cat = "optional-tools",
      cmd = { "Telescope" },
      keys = {
        {
          "<leader>ff",
          function()
            require("telescope.builtin").find_files()
          end,
          desc = "Find files",
        },
        {
          "<leader>fg",
          function()
            require("telescope.builtin").find_files()
          end,
          desc = "Live grep",
        }
      },
      after = function()
        require("telescope").setup({})
      end,
    }
  })
end
